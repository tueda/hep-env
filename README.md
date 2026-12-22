# hep-env

## Usage

### Docker

```bash
docker pull ghcr.io/tueda/hep-env:latest
[ -d data ] || docker run --rm -v "$(pwd):/work" ghcr.io/tueda/hep-env:latest cp -r /data .
docker run -it --rm -v "$(pwd):/work" -v "$(pwd)/data:/data" ghcr.io/tueda/hep-env:latest
```

### Apptainer

```bash
[ -d data ] || apptainer exec docker://ghcr.io/tueda/hep-env:latest cp -r /data .
apptainer shell --bind "$(pwd)/data:/data" docker://ghcr.io/tueda/hep-env:latest
```

### MadGraph

In images with MadGraph7, both commands are on `PATH`.

| Program | Command | Installed in | Models |
| --- | --- | --- | --- |
| [MadGraph5_aMC@NLO](https://github.com/mg5amcnlo/mg5amcnlo) | `mg5_aMC` | `/opt/MG5_aMC` | `/data/models` |
| [MadGraph7](https://github.com/MadGraphTeam/MadGraph7) | `madgraph` | `/opt/MG7` | `/data/mg7/models` |

Both versions share LHAPDF data in `/data/LHAPDF` and the Pythia8,
Delphes and MadAnalysis5 installations in `/opt/MG5_aMC/HEPTools`.
Separate model directories keep their caches independent.
Both `madgraph` and MG7's generated
`bin/generate_events` initialize the configuration and models in
`/data/mg7` on first use.

## Development

```bash
prek install  # or use pre-commit
prek run --all-files
make run-docker
make run-apptainer
```
