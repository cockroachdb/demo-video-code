### Prerequisites

* [CockroachDB](https://www.cockroachlabs.com/docs/stable/install-cockroachdb-mac.html)
* [edg](https://edg.run)
* [k3d](https://k3d.io)
* [Helm](https://helm.sh)
* [Docker](https://www.docker.com)

### Setup

Install Aegis

```sh
curl https://aegis.crdb.dev/connector.sh | sh
```

Add the chart repo

```sh
helm repo add cockroachdb-v2 https://charts.cockroachdb.com/v2 --force-update
helm repo update cockroachdb-v2
```

Start cluster

```sh
k3d cluster create local \
--api-port 6550 \
-p "26257:26257@loadbalancer" \
-p "8080:8080@loadbalancer" \
--agents 2 \
--k3s-arg "--node-label=topology.kubernetes.io/region=eu-west-2@server:*" \
--k3s-arg "--node-label=topology.kubernetes.io/region=eu-west-2@agent:*" \
--k3s-arg "--node-label=topology.kubernetes.io/zone=eu-west-2a@server:*" \
--k3s-arg "--node-label=topology.kubernetes.io/zone=eu-west-2a@agent:*"

# Run in all terminals.
export CTX="k3d-local"
```

Install Operator and CockroachDB

```sh
kubectl create namespace cockroach-ns --dry-run=client -o yaml | kubectl apply --context ${CTX} -f -

helm install crdb-operator cockroachdb-v2/cockroachdb-operator-chart \
--kube-context ${CTX} \
-n cockroach-ns \
-f ai_ml/aegis/helm/operator.yaml

kubectl rollout status deployment/cockroach-operator --context ${CTX} -n cockroach-ns --timeout 300s

kubectl wait --for=condition=Established --context ${CTX} \
crd/crdbclusters.crdb.cockroachlabs.com \
crd/crdbnodes.crdb.cockroachlabs.com --timeout 120s

helm install cockroachdb cockroachdb-v2/cockroachdb-chart \
--kube-context ${CTX} \
-n cockroach-ns \
-f ai_ml/aegis/helm/v26.4.0.yaml

sleep 10
kubectl wait pods -l app.kubernetes.io/component=cockroachdb --context ${CTX} -n cockroach-ns --for condition=Ready --timeout 300s
```

Install Chaos Mesh

```sh
kubectl create ns chaos-mesh --context ${CTX}

helm repo add chaos-mesh https://charts.chaos-mesh.org
helm repo update chaos-mesh

helm install chaos-mesh chaos-mesh/chaos-mesh \
--kube-context "$CTX" \
-n chaos-mesh \
--version 2.8.3 \
--set chaosDaemon.runtime=containerd \
--set chaosDaemon.socketPath=/run/k3s/containerd/containerd.sock

sleep 10
kubectl wait pods -n chaos-mesh -l app.kubernetes.io/instance=chaos-mesh --for condition=Ready --timeout 300s
```

Create database

```sh
cockroach sql -e "CREATE DATABASE IF NOT EXISTS demo" --insecure
```

Prepare URL (run in all terminals)

```sh
export URL="postgres://root@localhost:26257/demo?sslmode=disable"
```

Create objects and run workload

```sh
edg all \
--driver pgx \
--url ${URL} \
--config ai_ml/aegis/workload.edg \
--tui \
--pause
```

Create Aegis user and grants

```sh
cockroach sql --url "postgres://root@localhost:26257?sslmode=disable" <<'SQL'
CREATE USER IF NOT EXISTS aegis;
GRANT SYSTEM VIEWACTIVITY TO aegis;
GRANT SYSTEM VIEWCLUSTERSETTING TO aegis;
GRANT SYSTEM VIEWCLUSTERMETADATA TO aegis;
GRANT SYSTEM VIEWSYSTEMTABLE TO aegis;
ALTER ROLE aegis SET allow_unsafe_internals = true;
SQL
```

Cluster settings

```sh
# Valid.
cockroach sql -e "SET CLUSTER SETTING storage.max_sync_duration = '40s'" --insecure
cockroach sql -e "SET CLUSTER SETTING server.shutdown.connections.timeout = '25s'" --insecure
cockroach sql -e "SET CLUSTER SETTING server.shutdown.initial_wait = '15s'" --insecure
cockroach sql -e "SET CLUSTER SETTING sql.insights.latency_threshold = '25ms'" --insecure
cockroach sql -e "ALTER DATABASE demo CONFIGURE ZONE USING gc.ttlseconds = 600" --insecure

# Misconfigured.
cockroach sql -e "SET CLUSTER SETTING server.time_until_store_dead = '24h'" --insecure
cockroach sql -e "SET CLUSTER SETTING kv.snapshot_rebalance.max_rate = '1MiB'" --insecure
cockroach sql -e "SET CLUSTER SETTING admission.kv.enabled = false" --insecure
cockroach sql -e "SET CLUSTER SETTING admission.elastic_cpu.enabled = false" --insecure
```

Authenticate and connect Aegis

```sh
aegis-connector login

aegis-connector "postgres://aegis@127.0.0.1:26257?sslmode=disable" \
--name rob-k3d-local
```

Ask Aegis some questions so see the kinds of things it can help with.

> Have I misconfigured my cluster in any way? If so, show me what I need to run to fix things.

> I've installed Cockroach with the Kubernetes Operator, how do I upgrade without downtime?

> Create an alert that fires when you detect a full table scan in my demo database for the past 1 minute.

### Demo

Connect to CockroachDB

```sh
cockroach sql --insecure --set "prompt1 %/>"
```

Open the Aegis UI

```sh
open "https://aegis.crdb.dev"
```

Give Aegis time to complete the first check-in. It'll recommend you create an index and provide a `CREATE INDEX` statement you can copy and run in your CockroachDB SQL shell. Run it and watch both the latency drop and the alert/recommendation clear (this will take a short while).

Introduce a pod failure and watch Console > Network and Aegis > Alerts

```sh
kubectl apply -f ai_ml/aegis/chaos/node_failure.yaml

kubectl get podchaos -n chaos-mesh -w \
-o custom-columns='NAME:.metadata.name,DESIRED:.status.experiment.desiredPhase,SELECTED:.status.conditions[?(@.type=="Selected")].status,INJECTED:.status.conditions[?(@.type=="AllInjected")].status,RECOVERED:.status.conditions[?(@.type=="AllRecovered")].status,PHASE:.status.experiment.containerRecords[*].phase'
```

Aegis will raise an alert to tell you a node has gone down.

Delete the experiment and the node will rejoin the cluster (and the alert will clear).

```sh
kubectl delete -f ai_ml/aegis/chaos/node_failure.yaml
```

### Teardown

Everything (fastest, throws away the whole k3d cluster and any other docker images running on your machine).

```sh
make teardown
```
