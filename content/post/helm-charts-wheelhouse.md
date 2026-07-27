---
title: "Salt water to Helm Chart's wheel"
date: Thu, 14 Dec 2017 12:01:07 +0200
tags: ['blog', 'kubernetes', 'helm', 'chart', 'wheelhouse', 'k8s']
draft: false
---

<div class="paragraph lead">

Flexible way to perform configuration management actions in the Helm
chart’s.

</div>

<div class="paragraph">

We uses years Salt, Chef, Ansible, …​ to do complex configuration steps,
but when it came to implement a new feature in Helm Chart app folks once
again tend to fall back to bash, curl and the Helm hell templates.

</div>

<div class="sect1">

## TL;DR <a href="#_tldr" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

My use-case is simple. I want to update [Influxdb
chart](https://github.com/Mirantis/k8s-apps/tree/master/charts/influxdb).
and provide way to:

</div>

<div class="ulist">

- create database

- configure users

- access right’s

- continuous_queries

- retention policies

</div>

<div class="paragraph">

Quite common stuff when using influxdb. Additionally any lifecycle will
need scheduled cron job to prune data etc. which is nothing else then
kind of `query` to the backend.

</div>

<div class="paragraph">

Common use-case, but what a surprise the Chart did not had these
implemented. Not even upstream one. (well google upstream has users +
rights but still I was not satisfied.)

</div>

<div class="paragraph">

Wait, in general these and similar functions we already implemented
under "Salt/Chef" tools years ago. miss as well. There must be a huge
gap in functions available in what other charts as well.

</div>

</div>

</div>

<div class="sect1">

## Problem <a href="#_problem" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

First understand the facts:

</div>

<div class="ulist">

- Containers are good for isolation, high density, …​

- Docker runtime is good for standardized interface to containers

- Kubernetes is fitted for running large scale clustered production

- Helm is good for packaging and release management of the k8s apps

</div>

<div class="paragraph">

None of the above is know good for configuration management. And even
they do declarative, atomic and reusable. They fail to be imperative
when executing interaction and enforcing required state.

</div>

<div class="paragraph">

What I propose is to standardize bit a way we do "things" in the charts.
And for carefull reader, the article is also about standardization of
the metadata that are used to configure chart, cookbook, formula and
what ever will come next.

</div>

<div class="paragraph">

Obviously we can recognise these kind of tasks:

</div>

<div class="olist arabic">

1.  Server side application configuration, templates, system setup

2.  Client side executions, api calls

3.  Other maintenance procedures

</div>

<div class="paragraph">

And you probably wish to integrate with external resources as well.

</div>

<div class="ulist">

- write your actions declarative way rather than `bash+curl`, for
  example checking whether to `CREATE` or `ALTER` you may use
  `influxdb_continuous_query.present` state with an easy syntax prone
  errors.

- get and use realt-time setup from external systems (Vault, etcd, …​.)
  (not just what you have in configMap)

</div>

<div class="sect2">

### How the integration could work? <a href="#_how_the_integration_could_work" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="ulist">

- a side container to execute client side calls (like API)

- extend you application image with the config layer (example: Salt +
  desired formulas).

</div>

<div class="paragraph">

In the chart:

</div>

<div class="ulist">

- load configMap configuration files from formulas/cookbooks rather then
  from chart

- use in-build features of side-container configuration management tool
  to execute actions

- …​

</div>

<div class="paragraph">

The first point will be even more clear if you will have a look how we
treat "client"
[roles](https://salt-formulas.readthedocs.io/en/latest/intro/metadata-patterns.html#service-formula-roles)
in the [salt-formulas](https://github.com/salt-formulas) project. This
is usually worth during chart `post-init,post-upgrade` hook jobs and
cronjobs.

</div>

<div class="paragraph">

The second may help provide some help while configuring the application.
To be clear, we are not interested in replacing existing chart app
templates written in gotpl or fully reuse the existing features of 3rd
party configuration management.

</div>

<div class="paragraph">

What I am looking instead is simplification of small common tasks like
system configuration, checks, ops in declarative way.

</div>

</div>

</div>

</div>

<div class="sect1">

## Wheelhouse <a href="#_wheelhouse" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

So what is the way that don’t reinvent the wheel?

</div>

<div class="paragraph">

I propose extend `values.yaml` with simple structure like this:

</div>

<div class="listingblock">

<div class="title">

values.yaml

</div>

<div class="content">

``` highlight
# Invoking external configuration management tools to provide a particular feature set
wheelhouse:
  engine: salt
  image:  tcpcloud/salt-formulas:latest

  # Shared metadata, pillars, variables, attributes, data_bag
  pillar: {}

  # Listing of individual actions
  wheel:
    dummy_job_name: {}
      # Free structure to compose execution logic that fit the engine used.
```

</div>

</div>

<div class="paragraph">

I provide simple implementation of `job-initdb.yaml` that uses this
structure to setup influxdb database and it’s configuration.

</div>

<div class="sect2">

### Engine <a href="#_engine" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="paragraph">

My "DevOps kung-fu" has Salt taste, so in the examples below I will use
SaltStack Salt as configuration management.

</div>

<div class="paragraph">

In order to make the Helm Chart code even shorter, I pass whole
`wheelhouse` yaml structure to
[wheelhouse.py](https://github.com/epcim/wheelhouse/blob/master/wheelhouse.py)
that implements necessary loops and Salt client calls.

</div>

<div class="paragraph">

At the end the only required logic to execute it, takes just a four
lines of code. (An cherry-pic of 'init' job that will run all 'wheels'
specified.)

</div>

<div class="listingblock">

<div class="title">

job-initdb.yaml

</div>

<div class="content">

``` highlight
      containers:
      - name: influx-wheel-job-{{ $job_name }}
        image: {{ .Values.image }}
        volumeMounts:
        - name: wheelhouse-salt
          mountPath: /wh
        env:
         - name: PYTHONPATH
           value: /wh:$PYTHONPATH
         - name: INFLUXDB_HOST
           value: {{ template "influx-fullname" $ }}
        command:
          - "bash"
          - "-cx"
        args:
          - |
            /usr/bin/python <<-EOF
            import os
            import ruamel.yaml
            from string import Template
            import wheelhouse

            config = ruamel.yaml.YAML().load(Template('''\
{{ toYaml $wh |indent 15 }}
            ''').substitute(os.environ))

            recipe = ['initdb']
            wheelhouse.SaltWheel(config, recipe=recipe).runner()
            EOF
```

</div>

</div>

</div>

<div class="sect2">

### Image <a href="#_image" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="paragraph">

The image I use for container is multipurpose ubuntu + our salt-formulas
compilation: <a href="https://hub.docker.com/r/tcpcloud/salt-formulas/"
class="bare">https://hub.docker.com/r/tcpcloud/salt-formulas/</a>

</div>

<div class="paragraph">

For any serious work I would consider make it much smaller and possibly
use some features of
<a href="https://github.com/akatrevorjay/salty-whales"
class="bare">https://github.com/akatrevorjay/salty-whales</a> which I
tend to use for Salt formula testing.

</div>

</div>

<div class="sect2">

### Pillar <a href="#_pillar" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="paragraph">

Quite sure, if you will use Salt engine you will want to structure your
chart pillar the exactly same way as you structure your metadata for
salt formulas. This step will help to standardize metadata structure
cross your environment.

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
<td class="content">Literary we have failed in metadata management.
Chef, Ansible, Salt, Habitat have different metadata structure. That’s
not bad, that’s how inventions comes. Pain in the ass infact is that if
we started write helm chart’s we ignored these metadata at all and
started to structure chart <code>values.yaml</code> once again from
scratch without any standardization or validation schema.</td>
</tr>
</tbody>
</table>

</div>

<div class="paragraph">

Hmm, it’s an side topic. The above actually is not true for the
[salt-formulas](https://github.com/salt-formulas) project. The
`metadata` structure are the first place and even note everything is
perfect recent features we added move us forward. First of all, we keep
separated metadata for roles `client`, `server`. We isolate `service`
related metadat to `system` related. And for the sake of the thing we
also keep the deployment level overrides, that we call `cluster`.

</div>

<div class="paragraph">

Links:

</div>

<div class="ulist">

- [system-level](https://github.com/Mirantis/reclass-system-salt-model)
  shared metadata (production ready) **!!**

- [service-level](https://github.com/salt-formulas/salt-formula-salt/tree/master/metadata/service)
  metadata

</div>

<div class="paragraph">

For my use-case the pillar structure is 1:1 what my influxdb
[formula](https://github.com/salt-formulas/salt-formula-influxdb) needs
to setup database an configure.

</div>

<div class="listingblock">

<div class="title">

values.yaml

</div>

<div class="content">

``` highlight
  wheelhouse:
    pillar:
      influxdb:
        client:
          enabled: true
          server:
            protocol: http
            host: $INFLUXDB_HOST
            port: 8086
            user: admin
            password: password
          user:
            fluentd:
              name: fluentd
              password: password
              enabled: true
          database:
              1:
                name: new_year
                enabled: true
                retention_policy:
                  - name: a_year
                    duration: 52w
                    replication: 1
                    is_default: true
```

</div>

</div>

</div>

<div class="sect2">

### Wheel and Jobs sections. <a href="#_wheel_and_jobs_sections" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="paragraph">

Wheel section in the `wheelhouse:wheel` structure is "free of choice"
that fit’s the engine used. While it must keep this minimal schema:

</div>

<div class="listingblock">

<div class="title">

values.yaml

</div>

<div class="content">

``` highlight
    wheelhouse:
        wheel:
          <wheel_name>: {}
```

</div>

</div>

<div class="paragraph">

And for salt it’s I extend:

</div>

<div class="listingblock">

<div class="title">

values.yaml

</div>

<div class="content">

``` highlight
    wheelhouse:
        wheel:
          <wheel_name>:
             <state|module function>:
                - <args>
             ...
             state.apply:
                < raw sls file written in yaml >
```

</div>

</div>

<div class="paragraph">

The Job section on the other hand is to associate individual `wheel` to
unit’s that you wish to execute, as for example part of the
`job-initdb.yml` post-install container. As we tent to keep wheels
simple, the `job` holds the additional metadata.

</div>

<div class="listingblock">

<div class="title">

values.yaml

</div>

<div class="content">

``` highlight
    wheelhouse:
      job:
        <job_name>:
          recipe:
            - <wheel_name>
            - <wheel_name2>
          logging:
            severity: info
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
<td class="content">I still bit fight with this jobs structure as I
don’t fully accept it as it looks like today. But that’s the purpose of
this article, PoC and start an discussion for a best reusable
structure.</td>
</tr>
</tbody>
</table>

</div>

<div class="paragraph">

Again, for Salt may imagine to extend that for example as:

</div>

<div class="listingblock">

<div class="title">

values.yaml

</div>

<div class="content">

``` highlight
    wheelhouse:
      job:
        <job_name>:
          config:
            salt:
              minion: {}
```

</div>

</div>

</div>

</div>

</div>

<div class="sect1">

## Full example <a href="#_full_example" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="listingblock">

<div class="title">

values.yaml

</div>

<div class="content">

``` highlight
  wheelhouse:
    enabled: true
    engine: salt
    image:  tcpcloud/salt-formulas
    # Individual task specification
    job:
      initdb:
        wheel:
          - client
        logging:
          severity: debug
      cronjob:
        wheel:
          - minion_influxdb_config
          - prune_measurement

    pillar:
      influxdb:
        client:
          enabled: true
          server:
            protocol: http
            host: $INFLUXDB_HOST
            port: 8086
            user: admin
            password: password
          user:
            fluentd:
              name: fluentd
              password: password
              enabled: true
          database:
              initialdb:
                enabled: true
                name: initialdb
                retention_policy:
                  - name: a_year
                    duration: 52w
                    replication: 1
                    is_default: true
                query:
                  delete_h2o_quality_rt3: >-
                    DELETE FROM "h2o_quality" WHERE "randtag" = '3'
      # This section is only needed if I want to use influx module/state directly
      salt:
        minion:
            config:
              influxdb:
                host: localhost
                port: 8086

    wheel:
      client:
        state.apply:
          - influxdb.client
      prune_measurement:
        state.sls_id:
          - delete_h2o_quality_rt3
          - influxdb.query
      minion_influxdb_config:
        state.apply:
          /etc/salt/minion:
            file.serialize:
            - dataset_pillar:  salt:minion:config
            - formatter:       yaml
            - merge_if_exists: True
            - makedirs: True
```

</div>

</div>

<div class="paragraph">

Finally, my use-case is actually already satisfied by this snippet you
may find in the above example:

</div>

<div class="listingblock">

<div class="title">

values.yaml

</div>

<div class="content">

``` highlight
    wheel:
      client:
        state.apply:
          - influxdb.client
```

</div>

</div>

<div class="paragraph">

Which when called over job "init", does exactly what I specified on
`wheelhouse:pillar:influxdb:client`.

</div>

<div class="paragraph">

I have my full PR to influxdb chart here:
<a href="https://github.com/Mirantis/k8s-apps/pull/12"
class="bare">https://github.com/Mirantis/k8s-apps/pull/12</a>

</div>

</div>

</div>

<div class="sect1">

## Testing && make your hands dirty <a href="#_testing_make_your_hands_dirty" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

The external configuration management, state and it’s pillar structures
can be easily tested by:

</div>

<div class="listingblock">

<div class="content">

``` highlight
  git clone https://github.com/epcim/wheelhouse
  docker run -v $PWD/wheelhouse:/wheelhouse -ti tcpcloud/salt-formulas:latest /bin/bash
  /wheelhouse/wheelhouse.py
```

</div>

</div>

</div>

</div>

<div class="sect1">

## Summary <a href="#_summary" class="hanchor" data-arialabel="Anchor">🔗︎</a>

<div class="sectionbody">

<div class="paragraph">

We have spend years by tuning configuration management tools. So if you
were working hard they have now state of art:

</div>

<div class="ulist">

- templates

- metadata structures

- functions

- integrations

- tests

</div>

<div class="paragraph">

While on-boarding an K8s word we were never expected to throw away this
"golden egg" and start from scratch. I don’t say upstream charts are
wrong or ugly. I don’t blame gotpl and Helm at all.

</div>

<div class="paragraph">

I am disappointed if I see application configs as "templates" smashed in
`deployment/configmap.yaml`. Sure it has some good reasoning but I would
frequently rather provide core metadata in `values.yaml` and render the
template I use for 80% of my other environments.

</div>

<div class="paragraph">

What the hell, we did defined helm chart `.Values` structures from
scratch even we have had quite good examples in Chef and SaltStack,
Salt-Formulas, Ansible metadata/attributes structures.

</div>

<div class="paragraph">

It’s pain to see `gotpl` without many common things implemented and
lacking the flexibility of Erb or Jinja.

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
<td class="content">We can’t quickly rewrite all charts. But we can
slowly start using <code>wheelhouse</code> structure on values to do
things the "standardized" way.</td>
</tr>
</tbody>
</table>

</div>

<div class="paragraph">

Any comments and ideas are warmly welcome!

</div>

</div>

</div>
