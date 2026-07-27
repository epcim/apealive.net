---
title: "Salt NACL encryption for external pillars"
date: Tue, 19 Sep 2017 12:01:07 +0200
tags: ['blog', 'salt', 'devops', 'nacl', 'reclass']
draft: false
---

<div class="paragraph lead">

This article is about encrypting Satl external pillars with NACL.

</div>

<div class="sect1">

## TL;DR <a href="#_tldr" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

Salt NACL is based on another SaltStack project
[libnacl](https://github.com/saltstack/libnacl), an wrapper for
[libsodium](https://github.com/jedisct1/libsodium) and Salt nacl
resources
([module](https://github.com/saltstack/salt/blob/develop/salt/moduels/nacl.py),
[runner](https://github.com/saltstack/salt/blob/develop/salt/runners/nacl.py),
[renderer](https://github.com/saltstack/salt/blob/develop/salt/renderers/nacl.py)
and
[ext_pillar](https://github.com/saltstack/salt/blob/develop/salt/pillar/nacl.py)).

</div>

<div class="paragraph">

Overview of merged features to
[`develop`](https://github.com/saltstack/salt/pulls?utf8=%E2%9C%93&q=is%3Apr%20is%3Aclosed%20nacl)
branch:

</div>

<div class="ulist">

- NACL module, runner (around 2015.x)

- NACL update with secretbox, sealedbox (around 2017/Aug)

- NACL render with boxed syntax support `NACL[Cr7ptHere=]` (around
  2017/Aug)

- NACL ext_pillar (around 2017/Aug)

</div>

<div class="paragraph">

Open bugs:

</div>

<div class="ulist">

- <a href="https://github.com/saltstack/salt/pull/43564"
  class="bare">https://github.com/saltstack/salt/pull/43564</a>

- <a href="https://github.com/saltstack/salt/pull/43563"
  class="bare">https://github.com/saltstack/salt/pull/43563</a> or
  <a href="https://github.com/saltstack/salt/pull/43515"
  class="bare">https://github.com/saltstack/salt/pull/43515</a>

</div>

<div class="sect2">

### Overview <a href="#_overview" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="paragraph">

To securely deal with credentials, keys and any other private data in
Salt pillars you have couple of options to choose today.

</div>

<div class="ulist">

- [SDB](https://docs.saltstack.com/en/develop/ref/sdb/all/index.html) in
  general allows to store data in external database backend and access
  them with ACLs.

  <div class="ulist">

  - Vault SDB module

  - Immutalbe Secrets Manager SDB Module

  - Confidant

  - Etcd

  - Consul

  - …​

  </div>

- GPG module and pillar encryption

- NACL module

</div>

<div class="paragraph">

However if you employ one of the [ext_pillar
extensions](https://github.com/saltstack/salt/tree/develop/salt/pillar)
these features are not available, as we expect ext_pillar will already
provide rendered pillar data. No extra template rendering/parsing is
being performed.

</div>

<div class="paragraph">

We could easily write a support for that into the Salt but there are
also a down sides: As for example for SDB Vault, on each request to
render SDB links it will spawn huge number of queries to Vault backed.
Even for simple scenario that would be an overhead without a caching.

</div>

<div class="paragraph">

Gpg pillar encryption is in today stable version and even has support
for gpg render on
[ext_pillar](https://github.com/saltstack/salt/blob/develop/salt/pillar/gpg.py).
as short string will always end-up as multi line entry for each. The
obvious downside of using GPG is that any pillar item "value" of any
length will look like this:

</div>

<div class="listingblock">

<div class="title">

gpg-encrypted-pillar.yml

</div>

<div class="content">

``` highlight
  a-secret:
    -----BEGIN PGP MESSAGE-----
    Version: GnuPG v1
    hQEMAweRHKaPCfNeAQf9GLTN16hCfXAbPwU6BbBK0unOc7i9/etGuVc5CyU9Q6um
    QuetdvQVLFO/HkrC4lgeNQdM6D9E8PKonMlgJPyUvC8ggxhj0/IPFEKmrsnv2k6+
    cnEfmVexS7o/U1VOVjoyUeliMCJlAz/30RXaME49Cpi6No2+vKD8a4q4nZN1UZcG
    RhkhC0S22zNxOXQ38TBkmtJcqxnqT6YWKTUsjVubW3bVC+u2HGqJHu79wmwuN8tz
    m4wBkfCAd8Eyo2jEnWQcM4TcXiF01XPL4z4g1/9AAxh+Q4d8RIRP4fbw7ct4nCJv
    Gr9v2DTF7HNigIMl4ivMIn9fp+EZurJNiQskLgNbktJGAeEKYkqX5iCuB1b693hJ
    FKlwHiJt5yA8X2dDtfk8/Ph1Jx2TwGS+lGjlZaNqp3R1xuAZzXzZMLyZDe5+i3RJ
    skqmFTbOiA==
    =Eqsm
    -----END PGP MESSAGE-----
```

</div>

</div>

<div class="paragraph">

That is obviously quite hard to maintain if you manipulate your pillar
yamls with text editor.

</div>

<div class="paragraph">

With NACL it’s another story. First it’s based on \[libsodium\].

</div>

<div class="quoteblock">

> Sodium is a new, easy-to-use software library for encryption,
> decryption, signatures, password hashing and more. It is a portable,
> cross-compilable, installable, packageable fork of
> [NaCl](http://nacl.cr.yp.to/), with a compatible API, and an extended
> API to improve usability even further. Its goal is to provide all of
> the core operations needed to build higher-level cryptographic tools.

<div class="attribution">

— libsodium.org

</div>

</div>

<div class="paragraph">

With NACL with default setup the cipher is much shorter. And for short
input it have also have padding to output within minimal block size mask
(as far as I understand).

</div>

</div>

<div class="sect2">

### Use-Case with ext_pillar <a href="#_use_case_with_ext_pillar" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="paragraph">

While NACL in Salt can end-to-end encryption, the usage with ext_pillar
is way of simplified. It don’t replace sophisticated, enterprise level,
solutions as Vault.

</div>

<div class="paragraph">

External pillars in salt is a list of engines that can process the
pillar data in a pipeline. So you may use one external pillar backend to
provide the data with encrypted values and the other one later to
decrypt these.

</div>

<div class="paragraph">

Salt Master then operates with already unencrypted pillar data. The
benefit is processing speed and of course the ability to hide sensitive
information on your repository.

</div>

<div class="paragraph">

My Salt external pillars are distributed as git repository that holds
the
[reclass](https://github.com/salt-formulas/reclass).<sup>\[<a href="#_footnotedef_1" id="_footnoteref_1" class="footnote"
title="View footnote.">1</a>\]</sup> model of the deployment.

</div>

<div class="paragraph">

(an shared piece of [our model as an
example](https://github.com/Mirantis/reclass-system-salt-model))

</div>

</div>

<div class="sect2">

### Sealed and Secret box <a href="#_sealed_and_secret_box" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="paragraph">

When it comes to NACL implementation you have two options. `sealedbox`
or `secretbox`.

</div>

<div class="paragraph">

SecretBox is data encrypted using private key `sk`. Sealedbox is
encrypted using public key `pk`.

</div>

<div class="paragraph">

Recommend using Sealedbox because the one way encryption permits
developers to encrypt data for source control but not decrypt.

</div>

</div>

<div class="sect2">

### What is not in the article <a href="#_what_is_not_in_the_article" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="paragraph">

This tutorial don’t cover workflow for nacl key distribution, lifecycle
and secure storage.

</div>

<div class="paragraph">

For enterprise or large scale production environments you still want to
combide it with additional SDB options like Vault (there is a
possibility to mix native pillars and external pillars).

</div>

</div>

</div>

</div>

<div class="sect1">

## Setup <a href="#_setup" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

In order to get NACL configured you have to do couple of steps described
below. Full documentation is available on [SaltStack doc
page](https://docs.saltstack.com/en/develop/ref/modules/all/salt.modules.nacl.html).

</div>

<div class="sect2">

### Install prerequisite libraries <a href="#_install_prerequisite_libraries" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="listingblock">

<div class="content">

``` highlight
$ pip install --upgrade libnacl===1.5.2
```

</div>

</div>

<div class="admonitionblock caution">

<table>
<colgroup>
<col style="width: 50%" />
<col style="width: 50%" />
</colgroup>
<tbody>
<tr>
<td class="icon"><div class="title">
Caution
</div></td>
<td class="content">Ensure you have version at least 1.5.2</td>
</tr>
</tbody>
</table>

</div>

<div class="paragraph">

Optionally:

</div>

<div class="listingblock">

<div class="content">

``` highlight
$ apt install nacl-tools
```

</div>

</div>

</div>

<div class="sect2">

### Generate your secret and public key <a href="#_generate_your_secret_and_public_key" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="listingblock">

<div class="content">

``` highlight
$ salt-call --local nacl.keygen /etc/salt/pki/master/nacl

  local:
    saved sk_file:/etc/salt/pki/master/nacl  pk_file: /etc/salt/pki/master/nacl.pub
```

</div>

</div>

</div>

<div class="sect2">

### Configure salt master ext_pillars <a href="#_configure_salt_master_ext_pillars" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="listingblock">

<div class="title">

/etc/salt/master.d/master.conf

</div>

<div class="content">

``` highlight
nacl.config:
    box_type: sealedbox
    sk_file: /etc/salt/pki/master/nacl
    pk_file: /etc/salt/pki/master/nacl.pub

reclass: &reclass
  storage_type: yaml_fs
  inventory_base_uri: /srv/salt/reclass

master_tops:
  reclass: *reclass

ext_pillar:
  - reclass: *reclass
  - nacl: {}
```

</div>

</div>

</div>

<div class="sect2">

### Encrypt your secrets <a href="#_encrypt_your_secrets" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="paragraph">

We will use sealed box thus we keep our `sk_file` out of the model and
distributed independently. Our secrets will be encrypted with the
`pk_file` (public key). This one can be distributed with model on
pillar.

</div>

<div class="listingblock">

<div class="content">

``` highlight
$ salt-call --local nacl.enc 'my_secret_value' pk_file=/etc/salt/pki/master/nacl.pub

  hXTkJpC1hcKMS7yZVGESutWrkvzusXfETXkacSklIxYjfWDlMJmR37MlmthdIgjXpg4f2AlBKb8tc9Woma7q
```

</div>

</div>

<div class="paragraph">

When the key is defined in the master config you can use it from the
nacl runner:

</div>

<div class="listingblock">

<div class="content">

``` highlight
$ salt-run nacl.enc 'myotherpass'

  ADDFD0Rav6p6+63sojl7Htfrncp5rrDVyeE4BSPO7ipq8fZuLDIVAzQLf4PCbDqi+Fau5KD3/J/E+Pw=
```

</div>

</div>

</div>

<div class="sect2">

### NACL on ext_pillar <a href="#_nacl_on_ext_pillar" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sect3">

#### Encrypted values on pillar <a href="#_encrypted_values_on_pillar" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="paragraph">

Update reclass `class` holding pillar data, it’s as easy a enclose the
crypted data within the `NACL[crypted data]` envelope:

</div>

<div class="admonitionblock tip">

<table>
<colgroup>
<col style="width: 50%" />
<col style="width: 50%" />
</colgroup>
<tbody>
<tr>
<td class="icon"><div class="title">
Tip
</div></td>
<td class="content">The syntax is for sure the same for
non-ext_pillars</td>
</tr>
</tbody>
</table>

</div>

<div class="listingblock">

<div class="title">

/srv/salt/reclass/classes/cluster/region01/infra/test_nacl.yml

</div>

<div class="content">

``` highlight
parameters:
  my_pillar:
    my_nacl:
        key0: unencrypted_value
        key1: NACL[hXTkJpC1hcKMS7yZVGESutWrkvzusXfETXkacSklIxYjfWDlMJmR37MlmthdIgjXpg4f2AlBKb8tc9Woma7q]
```

</div>

</div>

<div class="paragraph">

Check pillar:

</div>

<div class="listingblock">

<div class="content">

``` highlight
$ salt cfg\* pillar.data |egrep 'my_nacl:' -A6
    my_nacl:
        ----------
        key0:
            unencrypted_value
        key1:
            my_secret_value
```

</div>

</div>

<div class="admonitionblock note">

<table>
<colgroup>
<col style="width: 50%" />
<col style="width: 50%" />
</colgroup>
<tbody>
<tr>
<td class="icon"><div class="title">
Note
</div></td>
<td class="content">for native pillars you should mark first line of
your pillar .yml with corresponding shebang header
<code>#!yaml|nacl</code>.</td>
</tr>
</tbody>
</table>

</div>

<div class="paragraph">

TODO: Use CLI,sed to update your pillar’s on the fly.

</div>

</div>

<div class="sect3">

#### large files <a href="#_large_files" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="listingblock">

<div class="content">

``` highlight
$ salt-call nacl.enc_file /tmp/cert.crt out=/srv/salt/env/dev/cert.nacl

# or more advanced
$ cert=$(cat /tmp/cert.crt)
$ salt-call --out=newline_values_only nacl.enc_pub data="$cert" > /srv/salt/env/dev/cert.nacl
```

</div>

</div>

<div class="admonitionblock note">

<table>
<colgroup>
<col style="width: 50%" />
<col style="width: 50%" />
</colgroup>
<tbody>
<tr>
<td class="icon"><div class="title">
Note
</div></td>
<td class="content"><code>/srv/salt/env/dev</code> is my
<code>salt://</code> path.</td>
</tr>
</tbody>
</table>

</div>

<div class="paragraph">

TODO: Add advanced example from our formulas

</div>

</div>

</div>

<div class="sect2">

### Usage of nacl module on native pillars <a href="#_usage_of_nacl_module_on_native_pillars" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="paragraph">

Besides that you may want to use NACL module on native pillars:

</div>

<div class="listingblock">

<div class="title">

mypillar.yml

</div>

<div class="content">

``` highlight
pillarexample:
    user: root
    password1: {{salt.nacl.dec('DRB7Q6/X5gGSRCTpZyxS6hlbWj0llUA+uaVyvou3vJ4=')|json}}
    cert_key: {{salt.nacl.dec_file('/srv/salt/env/dev/certs/example.com/cert.nacl')|json}}
    cert_key2: {{salt.nacl.dec_file('salt:///certs/example.com/cert2.nacl')|json}}
```

</div>

</div>

</div>

</div>

</div>

<div class="sect1">

## Summary <a href="#_summary" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

Finally a simple but robust solution for encrypted pillar values. (being
said, well you can’t encrypt keys or whole pillars yml’s this way). For
a serious enterprise level you still might have a need for external
credential store to employ common security policies as key/password
rotation, end-to-end, which these tools offer. Wort to mention that
external pillars are quite familiar in Salt community so we should push
hard to have features like SDB’s available for external pillars as well.

</div>

</div>

</div>

<div class="sect1">

## Other resources <a href="#_other_resources" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="ulist">

- <a
  href="https://docs.saltstack.com/en/develop/ref/modules/all/salt.modules.nacl.html"
  class="bare">https://docs.saltstack.com/en/develop/ref/modules/all/salt.modules.nacl.html</a>

- <a
  href="https://docs.saltstack.com/en/develop/ref/runners/all/salt.runners.nacl.html"
  class="bare">https://docs.saltstack.com/en/develop/ref/runners/all/salt.runners.nacl.html</a>

</div>

</div>

</div>

<div id="footnotes">

------------------------------------------------------------------------

<div id="_footnotedef_1" class="footnote">

[1](#_footnoteref_1). Reclass - Recursive external node classifier for
automation tools like Ansible, Puppet, and Salt.

</div>

</div>
