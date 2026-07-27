---
title: "Generate your .ssh/config"
date: Wed, 05 Jul 2017 10:31:07 +0200
tags: ['blog', 'gist', 'config', 'openssh']
draft: false
---

On ubuntu 16.04 is still an old version of OpenSSH client that don’t
support include statement’s on it’s `.ssh/config`.

I manage my `dotfiles` in git repos and one such is `.ssh/config.d`. The
script below is capable take that repo as source and generate the
configuration.
