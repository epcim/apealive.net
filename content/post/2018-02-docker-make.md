---
title: "Image builds with DockerMake"
date: Tue, 06 Mar 2018 15:01:07 +0200
tags: ['docker', 'containers', 'make', 'invoke']
draft: false
---

<div class="paragraph lead">

Dockerfile is nice, but it’s a puppet toy when it comes to scale. I am
looking for a solution to consistently build many docker images with
shared layers and consistent and predictable build workflow.

</div>

<div class="sect1">

## TL;DR <a href="#_tldr" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

My use-case is simple. I want to build matrix of docker images for
kitchen-salt CI, containerized Salt-Master and bare-bone OS
boilerplates. With Salt, salt formulas installed or without it at all.
That makes more than 60 image versions.

</div>

<div class="paragraph">

My matrix looks like:

</div>

<div class="listingblock">

<div class="title">

invoke.yaml

</div>

<div class="content">

``` highlight
matrix:
  dist:
    ubuntu:
    - trusty
    - xenial
    - bionic
    debian:
    - stretch
    centos:
    - 7
  salt:
    - stable
    - stable 2016.3
    - stable 2017.7
    - develop
  salt-formulas:
    - stable
    - nightly
```

</div>

</div>

</div>

</div>

<div class="sect1">

## Tools evaluated <a href="#_tools_evaluated" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

I did a simple search and found couple of tools that made me interested

</div>

<div class="ulist">

- [DockerMake](https://github.com/avirshup/DockerMake) (winner)

- [google builder](https://cloud.google.com/container-builder/docs)

- [Rocker](https://github.com/grammarly/rocker)

- [docker-makefile](https://github.com/mvanholsteijn/docker-makefile)

- <a
  href="https://windsock.io/automated-docker-image-builds-with-multiple-tags/"
  class="bare">https://windsock.io/automated-docker-image-builds-with-multiple-tags/</a>

- <a
  href="https://objectpartners.com/2017/09/20/docker-parameterized-builds-using-git-tags-part-1-of-2/"
  class="bare">https://objectpartners.com/2017/09/20/docker-parameterized-builds-using-git-tags-part-1-of-2/</a>

- RedHat build tools

</div>

</div>

</div>

<div class="sect1">

## DockerMake <a href="#_dockermake" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

I choosed [DockerMake](https://github.com/avirshup/DockerMake) as it is:

</div>

<div class="ulist">

- lite

- flexible enough

- logic/isolated/layers

- active in development

</div>

<div class="paragraph">

How it works you may find out from the following snippet.

</div>

<div class="listingblock">

<div class="title">

DockerMake.yaml

</div>

<div class="content">

``` highlight
    [first_image_name]:
      FROM: [named_base_image]
      build: |
        RUN [something]
        ADD [something else]
        [Dockerfile commands go here]
    [another_image_name]:
     requires:
       - [first_image_name]
     build: |
       [additional Dockerfile instructions]
```

</div>

</div>

<div class="paragraph">

For all features check `avirshup` repo or my final implementation for
[docker-salt-formulas](https://github.com/epcim/docker-salt-formulas/blob/master/DockerMake.yml).

</div>

</div>

</div>

<div class="sect1">

## Extend with "makefile" with PyInvoke <a href="#_extend_with_makefile_with_pyinvoke" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

DockerMake is worth to indepotently declare individual layers. However
if used standalone bit fails to use key/args in layer, image, variable
names.

</div>

<div class="paragraph">

To solve the issue I wrote simple "makefile" specification with
[PyInvoke](https://github.com/pyinvoke/invoke).

</div>

<div class="listingblock">

<div class="content">

        tasks.py     # Script to write tasks for pyinvoke
        invoke.yaml  # Configuration file (optional)

</div>

</div>

<div class="paragraph">

Finally to build images or list individual targets I run these options:

</div>

<div class="listingblock">

<div class="title">

usage.sh

</div>

<div class="content">

``` highlight
    inv --list
    inv all --dry
    inv all --dry-targets

    # build whole matrix
    inv all --push
    inv all --push -w    # warnings only: to survive on errors

    # individual targets
    # invoke [target] [--[args][=value]] [--push]
    invoke all --dry-targets --filter "{'target':'saltstack', 'salt': 'stable'}"
    invoke build wheelhouse --require "salt salt-formulas wheel" \
      --dist=debian --dist-rel=stretch \
      --salt=develop --formula-rev=nightly \
      --push
```

</div>

</div>

<div class="paragraph">

Good enough?

</div>

</div>

</div>
