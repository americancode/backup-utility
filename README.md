# Backup utility

This repository contains a Kubernetes job and its container image. The job
backs up MinIO/S3 buckets and PostgreSQL databases to an SMB-backed Kubernetes
volume, an S3-compatible destination bucket, or both.

Each destination uses the same relative path. For example, with
`BACKUP_PREFIX=k8s`, a PostgreSQL dump may be written as
`k8s/postgres/app/20260911T120000Z.dump`. The job builds archives and dumps in
the `emptyDir` workspace under `WORKDIR` before copying them to the configured
destinations.

## Deploying

Set the source configuration in `k8s/configmap.yaml` and the source
credentials in `k8s/secret.yaml`. Set the backup image in `k8s/job.yaml`.

| Destination | Kustomize directory | Destination settings |
| --- | --- | --- |
| SMB | [`k8s/`](k8s/kustomization.yaml) | Configure the share and leave `S3_TARGET_BUCKET` empty. |
| SMB and S3 | [`k8s/`](k8s/kustomization.yaml) | Configure the share and the S3 destination. |
| S3 | [`overlays/s3-only/`](overlays/s3-only/kustomization.yaml) | Configure the S3 destination. This overlay omits the SMB resources and mount. |

### SMB archive volume

Use an existing SMB share that the worker nodes can reach. Check for the
driver with `kubectl get csidriver smb.csi.k8s.io` and follow the
[driver installation instructions](https://github.com/kubernetes-csi/csi-driver-smb/blob/master/charts/README.md)
if it is missing.

The SMB deployment includes these example manifests alongside the Job.

| Manifest | Role |
| --- | --- |
| [`k8s/pv.yaml`](k8s/pv.yaml) | Defines the static `ReadWriteMany` volume `backup-smb-pv` and points the CSI driver to the existing share. |
| [`k8s/pvc.yaml`](k8s/pvc.yaml) | Binds `backup-smb-pvc` to that PV using `spec.volumeName`. Both use an empty `storageClassName` for static binding. |
| [`k8s/smb-secret.yaml`](k8s/smb-secret.yaml) | Supplies `username`, `password`, and an optional `domain` to the driver. |
| [`k8s/job.yaml`](k8s/job.yaml) | Mounts `backup-smb-pvc` at `/backup-archive`, the default `PVC_BACKUP_DIR`. |

For example, to archive to `//nas.example.com/backups` in the `default`
namespace, set `spec.csi` in [`k8s/pv.yaml`](k8s/pv.yaml) as follows.

```yaml
csi:
  driver: smb.csi.k8s.io
  volumeHandle: "nas.example.com##backups"
  volumeAttributes:
    source: //nas.example.com/backups
  nodeStageSecretRef:
    name: backup-smb-credentials
    namespace: default
```

Use a cluster-unique `volumeHandle` and fill in the SMB Secret in your
deployment copy. The SMB account needs permission to create directories, write
files, and rename them on the share. For another namespace, update
`nodeStageSecretRef.namespace` to match and use that namespace in the commands
below. [SMB CSI driver PV/PVC parameters](https://github.com/kubernetes-csi/csi-driver-smb/blob/master/docs/driver-parameters.md#pvpvc-usage)

Apply the manifests and verify the mount through a completed backup.

```sh
kubectl apply -n default -k k8s/
kubectl get pv backup-smb-pv
kubectl get pvc -n default backup-smb-pvc
kubectl logs -n default -f job/minio-postgres-backup
```

The claim should show `Bound`. After the Job logs `Backup complete`, check the
share for the archive. With `BACKUP_PREFIX=k8s`, the example dump above appears
at `//nas.example.com/backups/k8s/postgres/app/20260911T120000Z.dump`. If the
claim binds but the Pod is stuck starting, describe the Pod and look for
`FailedMount` events.

The PV advertises 100 GiB for Kubernetes binding. Set storage quota and
retention on the SMB server.

### S3-compatible archive bucket

Use an existing destination bucket with a dedicated write account. Set these
values in `k8s/configmap.yaml` to enable uploads.

```yaml
S3_TARGET_ENDPOINT: https://s3.example.com
S3_TARGET_BUCKET: database-and-minio-backups
S3_TARGET_ALIAS: backup-s3
S3_TARGET_API: S3v4
S3_TARGET_PATH: auto
```

Alias, API, and path style are optional and default to the values shown. The
destination alias must differ from the MinIO source alias. If the destination
and source share an endpoint, explicitly select source buckets with
`MINIO_BUCKETS` and leave the archive bucket out.

Set `S3_TARGET_ACCESS_KEY` and `S3_TARGET_SECRET_KEY` in
`k8s/s3-secret.yaml` and apply it in the job namespace.

```sh
kubectl apply -f k8s/s3-secret.yaml
```

Apply `kubectl apply -k k8s/` to write to both the SMB share and the archive
bucket. For S3 alone, apply the overlay instead.

```sh
kubectl apply -k overlays/s3-only/
```

To change the destination for a Job that already exists, use a fresh Job name
or recreate the completed Job so Kubernetes accepts the updated pod template.

## Source and backup settings

MinIO source buckets are enabled with `MINIO_ENDPOINT` and selected with
`MINIO_BUCKETS`. Credentials are `MINIO_ACCESS_KEY` and `MINIO_SECRET_KEY`.
`MINIO_API` and `MINIO_PATH` default to `S3v4` and `auto`.

PostgreSQL can use the standard libpq variables (`PGHOST`, `PGPORT`, `PGUSER`,
`PGDATABASE`, and `PGPASSWORD`). Set `PGDATABASES` for multiple databases on one
server, or use `DATABASE_URL` for a single connection string.

`BACKUP_PREFIX` defaults to `backups`. `WORKDIR` defaults to `/backup/work` and
is always extended with the backup timestamp for isolation.

## Container user and certificates

The image runs as the non-root `backup` user (UID/GID 65532). The CA
certificate source and generated certificate directories are writable by that
user's group, allowing a mounted or copied `.crt` file to be followed by:

```sh
update-ca-certificates
```

The image installs the PostgreSQL client and archive tools from Alpine's stable
repositories. Alpine 3.25 ships PostgreSQL 19 client tools. If you plan to
restore a dump to an older PostgreSQL major version, verify the restore against
that version. [PostgreSQL dump compatibility](https://www.postgresql.org/docs/19/app-pgdump.html#PG-DUMP-NOTES)

The image installs the [MinIO AIStor Client](https://docs.min.io/aistor/reference/cli/)
as `mc`. It pins the `11.0.0-edge` release by SHA-256 for Linux AMD64 and
ARM64 to pick up security fixes in its Go dependencies.
