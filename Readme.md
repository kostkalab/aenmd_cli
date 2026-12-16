
## aenmd_cli

### Command line interface for the aenmd R package

- [Introduction](#introduction)
- [Quickstart with Docker or Podman](#quickstart-with-docker-or-podman)
- [Running the previous release](#running-the-previous-release)
- [Using the CLI without Docker](#using-aenmd_cli-without-docker)
- [Building and testing the 0.4.0 image](#building-and-testing-the-040-image)
- [Notes](#notes-about-aenmd_cli-with-docker)
    - [Interacting with the container directly](#running-aenmd_clir-directly)
    - [Input/output when docker is running in a VM](#inputoutput-files-when-docker-is-running-in-a-virtual-machine)
    - Example: `aenmd_cli` in vanilla Ubuntu 22.04
#### Introduction

This repository contains a simple command line interface (CLI) for the `aenmd` `R` package available [at this repository](https://github.com/kostkalab/aenmd). `aenmd` annotates variant/transcript pairs with premature termination codons with predicted escape from nonsense-mediated decay.

With the CLI this can be done  without interacting with the  `R programming language` directly, and `aenmd` can be integrated into processing workflows more easily. We also provide a Dockerfile (and image).

The CLI 0.4.0 image uses aenmd 0.4.0 and the Ensembl 105 annotation data package 0.3.2. Its base image uses Bioconductor 3.24 and R 4.6.2.

#### Quickstart with Docker or Podman

```bash
#- download docker image
docker pull ghcr.io/kostkalab/aenmd_cli:v0.4.0

#- check if the aenmd_cli image has been installed
docker image ls | grep aenmd_cli
#- output should look something like:
#  ghcr.io/kostkalab/aenmd_cli  v0.4.0    ...

#- download script to run aenmd
wget https://raw.githubusercontent.com/kostkalab/aenmd_cli/v0.4.0/src/run_aenmd_cli.sh
chmod u+x ./run_aenmd_cli.sh
#- download input file (example vcf)
wget https://raw.githubusercontent.com/kostkalab/aenmd/a3d76fa67e7cdb5581c904d900d52b5f73116023/inst/extdata/clinvar_20221211_noinfo_sample1k.vcf.gz

#- run aenmd_cli container via shell script
./run_aenmd_cli.sh -i "$PWD/clinvar_20221211_noinfo_sample1k.vcf.gz" -o "$PWD/aenmd_output_file.vcf"
```
Podman is also an option

```bash
#- use podman instead of docker
./run_aenmd_cli.sh -p -i /my/input/file.vcf -o /my/output/file.vcf
#- get help
./run_aenmd_cli.sh -h
# 
# Runs aenmd_cli inside a docker container.
# Short option are for interacting with this script, related to passing 
# input/output to aenmd_cli.R. Actual options to aenmd_cli.R are long options:
# 
# -b PATH    don't use docker, use existing aenmd installation. PATH points 
#            to the directory containig the aenmd_cli.R script.
# -p         use podman instead of docker
# -i FILE    input file. If -I is given, relative to the directory given there
# -I DIR     if podman/docker run inside a VM, directory in the VM where
#            input file is located
# -o FILE    output file. If -O given, relative to the directory given there
# -O DIR     if podman/docker run inside a VM, directory in the VM where
#            output file is located
# -v         print progress
# -5 NUM     Distance (in bp) for CSS-proximal NMD escape rule (5' rule).
#            That is, PTCs within NUM bp downstream of the CSS (5' boundary) 
#            are predicted to escape NMD. If omitted: 150
# -3 NUM     Distance (in bp) for penultimate exon NMD escape rule (3' rule).
#            That is, PTCs within NUM bp upstream of the penultimate exon 
#            3'-end are predicted to escape NMD. If omitted: 50
```

#### Running the previous release

For aenmd 0.3.11, use the CLI `v0.3.7` image and the legacy wrapper pinned below. This revision of the wrapper explicitly selects the `v0.3.7` image. The wrapper in the original `v0.3.7` Git tag uses an unversioned local image name.

```bash
docker pull ghcr.io/kostkalab/aenmd_cli:v0.3.7
wget -O run_aenmd_cli-v0.3.7.sh \
    https://raw.githubusercontent.com/kostkalab/aenmd_cli/6ab725eaa4d8bfd52bd428940e51a653b87fabd5/src/run_aenmd_cli.sh
chmod u+x ./run_aenmd_cli-v0.3.7.sh
./run_aenmd_cli-v0.3.7.sh -i /my/input/file.vcf -o /my/output/legacy.vcf
```

For Podman, use `podman pull` and pass `-p` to the wrapper. The `v0.4.0-bioc317` test image pairs Bioconductor 3.17 with aenmd 0.4.0.

#### Using `aenmd_cli` without Docker

Use an existing R installation with aenmd 0.4.0, its annotation data package, `argparse`, and `cli`. See the [aenmd repository](https://github.com/kostkalab/aenmd) for package installation instructions.

##### Using `run_aenmd_cli.sh` without docker

From the checkout root, use `-b ./src` to point the wrapper to the R script.

```bash
./src/run_aenmd_cli.sh -b ./src -i /my/input/file.vcf -o /my/output/file.vcf
```

##### Using `aenmd_cli.R`

Alternatively, we can forgo `run_aenmd_cli.sh` and run `aenmd_cli.R` directly; for example:

```bash
./src/aenmd_cli.R -i /my/input/file.vcf  \
              -o /my/output/file.vcf \
              -3 50                  \
              -5 150                 \
```

#### Building and testing the 0.4.0 image

Build from the CLI checkout root. The Dockerfile installs the two package tarballs bundled in `dat/`.

```bash
podman build -t aenmd_cli:v0.4.0 .
podman build \
    --build-arg BIOCONDUCTOR_IMAGE=bioconductor/bioconductor_docker:RELEASE_3_17 \
    -t aenmd_cli:v0.4.0-bioc317 .
```

The tests use the ClinVar fixture from a sibling `aenmd` checkout. Run the tests with the same Podman account that built the images.

```bash
./test-container.sh                 # Compare both images with the native ClinVar output
./test-container.sh --extended      # Check mixed indels, the package suite, and the wrapper
./test-container.sh --all-variants  # Compare all 1,000 ClinVar inputs alone and in a batch
```

If you built the images with rootful Podman, run the whole test script with `sudo`, for example `sudo ./test-container.sh --extended`.

#### Notes about `aenmd_cli` with docker

##### Running `aenmd_cli.R` directly:

Running `run_aenmd_cli.sh` is supposed to make accessing the container supplying `aenmd_cli.R` more intuitive, but it is not necessary:

```bash
image=ghcr.io/kostkalab/aenmd_cli:v0.4.0
docker run --rm "$image" --help
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \
    --mount type=bind,src=/my/input,dst=/input,readonly \
    --mount type=bind,src=/my/output,dst=/output \
    "$image" -i /input/file.vcf -o /output/file.vcf
```

##### Input/output files when docker is running in a virtual machine

Sometimes docker/podman run in virtual machines (e.g., Mac).
This means that that input/output files need to be passed between three entities:

`host OS <-> VM <-> Container with aenmd`

For example, on the host OS we have input/output files as

```bash
host OS:
--------
input  = /my_proj/input/file.vcf
output = /my_proj/output/file.vcf
```

Which could then accessible under a different path in the VM.
For example, we might have been using `podman` like

```bash
#- make /my_proj accessible in podman
podman machine init -v /my_proj:/mnt/MYPROJ
```
Then input/output files in the VM are 

```bash
VM
--
input  = /mnt/MYPROJ/input/file.vcf
output = /mnt/MYPROJ/output/file.vcf
```

In this case, we need to inform `aenmd_cli` about the files' names in the VM:

```bash
#- Paths when docker/podman run inside a VM
$ ./run_aenmd_cli.sh -p                  \
                     -I /mnt/MYPROJ      \
                     -O /mnt/MYPROJ      \
                     -i /input/file.vcf  \
                     -o /output/file.vcf
```

This will essentially result in the following command being executed:

```bash
podman run \
    --mount type=bind,readonly=true,src=/mnt/MYPROJ/input/file.vcf,dst=/aenmd/input/input.vcf \
    --mount type=bind,readonly=false,src=/mnt/MYPROJ/output/file.vcf,dst=/aenmd/output/output.vcf \
    ghcr.io/kostkalab/aenmd_cli:v0.4.0 \
    -i /aenmd/input/input.vcf -o /aenmd/output/output.vcf
```

##### Example: setting up aenmd_cli using vanilla Ubuntu 22.04

Here we do a comprehensive setup of `aenmd_cli` starting with a vanilla Ubuntu 22.04. We have been using `podman machine` on a Mac (using 8 GB of RAM), but we hope by starting with a generic setup these instructions will be broadly useful.

* Start Ubuntu 22.04
This is not strictly necessary, we just do this to achieve a controlled environment. Note that we will be root user (inside the container) after the following command:
```
#- run ubuntu kinetic (privileged, since we'll run podman inside)
$ podman run    --interactive           \
                --tty                   \
                --name aemnd_container  \
                --privileged            \
                ubuntu:22.04
```

* Next, we install some necessary tools:
```
$ apt-get -y update
$ apt-get -y install podman
$ apt-get -y install git
$ apt-get -y install wget
```

* Next we create and change into a "regular" user named "tst"
```
$ adduser --disabled-password --gecos "" tst
$ su tst
$ cd
``` 

* Next, we pull the `aenmd_cli` container image
```
$ podman pull ghcr.io/kostkalab/aenmd_cli:v0.4.0
$ podman image ls | grep aenmd_cli #- should find it
```

* Next, we get the script to run `aenmd_cli` comfortably from the command line
```
$ wget https://raw.githubusercontent.com/kostkalab/aenmd_cli/v0.4.0/src/run_aenmd_cli.sh
$ chmod u+x ./run_aenmd_cli.sh
```

* Next, we download an example `vcf` file from the `aenmd` GitHub repository
```
$ wget https://raw.githubusercontent.com/kostkalab/aenmd/a3d76fa67e7cdb5581c904d900d52b5f73116023/inst/extdata/clinvar_20221211_noinfo_sample1k.vcf.gz
```

* Finally, we run `aenmd` using the container image we pulled from the GitHub container registry:
```
$ ./run_aenmd_cli.sh -p -i "$PWD/clinvar_20221211_noinfo_sample1k.vcf.gz" -o "$PWD/aenmd_output_file.vcf"
```
