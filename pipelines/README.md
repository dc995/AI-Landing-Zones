# On-Premises Jenkins Pipelines

All pipeline samples, Jenkinsfiles, and "awesome" pipeline reference lists for this repo must live under the `pipelines/` directory. This keeps Terraform landing-zone guidance separate from CI/CD implementation details.

## Expectations

- **Platform**: The on-premises Jenkins platform is the authoritative pipeline runner for on-prem executions that deploy the Terraform landing zone.
- **Artifacts**: Store Jenkinsfiles, shared library snippets, and markdown guides (including any curated "awesome" lists for pipelines) inside this folder.
- **Security**: Do not copy production secrets into sample pipelines. Reference Key Vault or secret managers instead.
- **Documentation**: Each pipeline sample must describe required environment variables, credential bindings, and how it consumes the Terraform root module.

> If a new pipeline example is added elsewhere, relocate it into this directory to stay compliant with banking governance requirements.
