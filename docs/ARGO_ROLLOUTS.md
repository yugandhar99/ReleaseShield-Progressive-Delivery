# ReleaseShield Phase 4 — Progressive Delivery

## Environment

- Local Kind Kubernetes cluster
- Argo Rollouts controller v1.10.2
- Separate canary workload
- Original ReleaseShield Deployment remains independent

## Reproduce the canary exercise

On a fresh Kind cluster with Argo Rollouts installed:

1. Build and load the application image:

   docker build --pull -t releaseshield:canary-v1 .
   kind load docker-image releaseshield:canary-v1 --name releaseshield-lab

2. Deploy the v1.0.0 baseline:

   kubectl --context kind-releaseshield-lab apply -f k8s/rollouts/canary.yaml

3. Wait for the initial Rollout to become healthy.

4. Apply the v1.1.0 configuration:

   kubectl --context kind-releaseshield-lab apply -f k8s/rollouts/canary-v1.1.0.yaml

5. Verify the 25% pause and new application version.

6. Promote once and verify the 50% pause.

7. Promote again and verify 100% rollout completion.

Use:

   kubectl argo rollouts get rollout releaseshield-canary --context kind-releaseshield-lab -n releaseshield

To advance a pause:

   kubectl argo rollouts promote releaseshield-canary --context kind-releaseshield-lab -n releaseshield

## Local evidence

- Initial release: 4/4 healthy replicas
- 25% checkpoint: 3 stable, 1 canary
- 50% checkpoint: 2 stable, 2 canary
- Final promotion: 4/4 v1.1.0 replicas
- Readiness and synthetic checkout verified successfully
- Original application remained available

## Limitations

- Both versions use the same application image; APP_RELEASE changes.
- Without a traffic router, weights approximate replica distribution.
- Promotion is manual; automated metric-based rollback is not implemented.
- Do not apply the baseline manifest to an existing promoted
  rollout unless intentionally testing a return to v1.0.0.
