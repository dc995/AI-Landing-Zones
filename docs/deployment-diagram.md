# AI Landing Zone Deployment Diagram

## Overview

The following Mermaid diagram summarizes the sandbox deployment captured in `docs/deployment-audit.md` for resource group `ai-lz-rg-sbxus01`. It highlights networking, data, application, and operations components along with their relationships.

```mermaid
graph TD
    rg["ai-lz-rg-sbxus01<br/>Resource Group"]

    subgraph net["Networking"]
        vnet["Virtual Network<br/>ai-lz-vnet-sbxus01"]
        fw["Azure Firewall<br/>ai-alz-fw"]
        waf["App Gateway WAF Policy<br/>ai-alz-waf-policy"]
        bastion["Azure Bastion<br/>ai-alz-bastion"]
        nsg["NSGs & Route Tables"]
        pips["Public IPs<br/>fw & bastion"]
        dns["Private DNS Zones<br/>+ VNet Links"]
        pe["Private Endpoints<br/>(APIM, Storage, KV, Cosmos, Search, etc.)"]
    end

    subgraph data["Data & Secrets"]
        kv["Key Vaults<br/>genai-kv-0vms / foundry-kv-6fqdx"]
        stg["Storage Accounts<br/>genaisa0vms / foundrythisfndrysa6fqdx"]
        cosmos["Cosmos DB Accounts"]
        search["Azure AI Search<br/>ai-alz-ks-ai-search-0vms / foundry..."]
        appcfg["App Configuration<br/>genai-appconfig-0vms"]
    end

    subgraph app["App & Compute"]
        apim["API Management<br/>ai-alz-apim-0vms"]
        contenv["Container App Env<br/>ai-alz-container-app-env-0vms"]
        acr["Container Registry<br/>genaicr0vms"]
        bing["Bing Grounding<br/>ai-alz-ks-bing-grounding-0vms"]
        aifoundry["Azure AI Foundry<br/>ai-foundry-0vms + project"]
        vms["Compute VMs<br/>ai-alz-buildvm / ai-alz-jumpvm"]
    end

    subgraph ops["Operations & Monitoring"]
        law["Log Analytics Workspace<br/>ai-alz-law"]
    end

    rg --> vnet
    vnet --> fw
    vnet --> bastion
    vnet --> pe
    fw --> waf
    fw --> nsg
    fw --> pips
    pe --> dns

    rg --> kv
    rg --> stg
    rg --> cosmos
    rg --> search
    rg --> appcfg

    rg --> apim
    rg --> contenv
    rg --> acr
    rg --> bing
    rg --> aifoundry
    rg --> vms

    rg --> law
```

> **Note:** Adjust component names or add more detail as the landing zone architecture evolves. This diagram should be regenerated whenever the deployment audit identifies significant changes.
