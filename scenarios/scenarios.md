# Microsoft Foundry Network Security — Test Scenarios

This document describes the test scenarios recommended to evaluate the network security functionality of Microsoft Foundry. Each scenario includes a description, the functionality under test, the minimum required components, an architecture diagram, and test steps.

---

## Table of Contents

1. [Scenario 1 — Private Endpoint for Inbound Access (Public Access Disabled)](#scenario-1--private-endpoint-for-inbound-access-public-access-disabled)
2. [Scenario 2 — Selected Networks / IP Filtering for Inbound Access](#scenario-2--selected-networks--ip-filtering-for-inbound-access)
3. [Scenario 3 — Managed Virtual Network — Allow Internet Outbound](#scenario-3--managed-virtual-network--allow-internet-outbound)
4. [Scenario 4 — Managed Virtual Network — Allow Only Approved Outbound](#scenario-4--managed-virtual-network--allow-only-approved-outbound)
5. [Scenario 5 — Managed Private Endpoints to Dependent Services](#scenario-5--managed-private-endpoints-to-dependent-services)
6. [Scenario 6 — BYO Virtual Network with VNet Injection (Agent Service)](#scenario-6--byo-virtual-network-with-vnet-injection-agent-service)
7. [Scenario 7 — Hub-and-Spoke with Azure Firewall for Egress Control](#scenario-7--hub-and-spoke-with-azure-firewall-for-egress-control)
8. [Scenario 8 — Agent Tools with Network Isolation (Private MCP)](#scenario-8--agent-tools-with-network-isolation-private-mcp)
9. [Scenario 9 — On-Premises Access via VPN Gateway](#scenario-9--on-premises-access-via-vpn-gateway)
10. [Scenario 10 — On-Premises Access via Application Gateway](#scenario-10--on-premises-access-via-application-gateway)
11. [Scenario 11 — DNS Resolution Validation for Private Endpoints](#scenario-11--dns-resolution-validation-for-private-endpoints)
12. [Scenario 12 — Trusted Azure Services Access with Network Rules](#scenario-12--trusted-azure-services-access-with-network-rules)

---

## Scenario 1 — Private Endpoint for Inbound Access (Public Access Disabled)

### Description

Secure inbound access to a Microsoft Foundry resource by disabling public network access and creating a **private endpoint** in a customer-managed virtual network. A test VM (or Azure Bastion jump box) inside the VNet validates that the Foundry portal, APIs, and projects are reachable only through the private endpoint. Clients outside the VNet are blocked.

### Functionality Under Test

- Private endpoint creation targeting the Foundry resource (`Microsoft.CognitiveServices/accounts`)
- Public network access **disabled** on the Foundry resource
- Private DNS zone configuration for `privatelink.cognitiveservices.azure.com`
- VNet link for DNS zone to enable private IP resolution
- Foundry portal and API access from inside the VNet
- Confirmation that public access is blocked from outside the VNet

### Minimum Required Components

| Component | Details |
|---|---|
| Foundry Resource + Project | With public network access **disabled** |
| Azure Virtual Network | At least one subnet for the private endpoint |
| Private Endpoint | Targeting `Microsoft.CognitiveServices/accounts` |
| Private DNS Zone | `privatelink.cognitiveservices.azure.com` linked to VNet |
| Test VM / Azure Bastion | Inside the VNet to validate connectivity |

### Diagram

```mermaid
flowchart LR
    subgraph Customer VNet - 10.0.0.0/16
        VM[Test VM / Bastion]
        PE["Private Endpoint<br/>(Microsoft.CognitiveServices/accounts)"]
        DNS["Private DNS Zone<br/>privatelink.cognitiveservices.azure.com"]
    end

    VM -- "resolves via" --> DNS
    VM -- "connects to" --> PE
    PE -- "Private Link" --> Foundry[Foundry Resource<br/>+ Project]

    Internet((Public Internet)) -. "❌ Blocked<br/>(PNA = Disabled)" .-> Foundry

    style Internet fill:#fee,stroke:#c00
    style PE fill:#cef,stroke:#09c
    style Foundry fill:#efe,stroke:#0a0
```

### Test Steps

1. Deploy a Foundry resource with public network access set to **Disabled** and a project.
2. Create a private endpoint targeting the Foundry resource in the VNet's PE subnet.
3. Create and link the `privatelink.cognitiveservices.azure.com` private DNS zone to the VNet.
4. From the test VM inside the VNet, run `nslookup <foundry-endpoint>` and confirm it resolves to a private IP (e.g., `10.0.2.4`).
5. From the test VM, access the Foundry portal and API — verify access succeeds.
6. From a machine **outside** the VNet, confirm that access to the Foundry resource is blocked.

---

## Scenario 2 — Selected Networks / IP Filtering for Inbound Access

### Description

Instead of fully disabling public access, configure the Foundry resource to allow access from **selected networks** — specific IP addresses and/or virtual networks. This provides a middle ground between fully public and fully private, allowing designated corporate egress IPs while blocking all other traffic.

### Functionality Under Test

- Public network access set to **Enabled from selected IP addresses**
- IP-based firewall rules on the Foundry resource
- VNet service endpoint or private endpoint combined with IP filtering
- Access allowed from listed IPs and denied from unlisted IPs
- Validation from both allowed and blocked sources

### Minimum Required Components

| Component | Details |
|---|---|
| Foundry Resource + Project | With public access set to **Selected networks** |
| Allowed IP Address(es) | Corporate egress IP(s) to allowlist |
| Azure Virtual Network | *(Optional)* With VNet rule or private endpoint |
| Test Machine (Allowed IP) | Machine whose public IP is in the allowlist |
| Test Machine (Blocked IP) | Machine whose public IP is **not** in the allowlist |

### Diagram

```mermaid
flowchart LR
    Corp[Corporate Network<br/>Egress IP: 203.0.113.10] -- "✅ Allowed<br/>(IP in allowlist)" --> Foundry[Foundry Resource<br/>PNA = Selected Networks]

    subgraph Customer VNet
        VM[Test VM]
        PE["Private Endpoint<br/>(optional)"]
    end

    VM -- "✅ Allowed<br/>(VNet rule or PE)" --> Foundry
    PE --> Foundry

    Attacker[Unknown Client<br/>IP: 198.51.100.5] -. "❌ Blocked<br/>(IP not in allowlist)" .-> Foundry

    style Corp fill:#efe,stroke:#0a0
    style Attacker fill:#fee,stroke:#c00
    style PE fill:#cef,stroke:#09c
    style Foundry fill:#eef,stroke:#66c
```

### Test Steps

1. Deploy a Foundry resource with public network access set to **Selected networks**.
2. Add your corporate egress IP to the firewall allowlist.
3. *(Optional)* Create a private endpoint and/or VNet rule for the VNet.
4. From a machine with the allowed IP, access the Foundry portal — verify access succeeds.
5. From a machine with a different (unlisted) IP, confirm access is denied with a `403 Forbidden` response.
6. *(Optional)* From the test VM inside the VNet, verify access via the private endpoint works regardless of IP filtering.

---

## Scenario 3 — Managed Virtual Network — Allow Internet Outbound

### Description

Enable the **managed virtual network** isolation feature on a Foundry resource in **Allow Internet Outbound** mode. In this mode, Microsoft provisions a managed VNet that secures all Agent compute. Outbound traffic to the internet is allowed, but the Agents run inside a managed network boundary. This is the less restrictive of the two managed VNet modes and is suitable for workloads that need broad internet connectivity.

### Functionality Under Test

- Managed virtual network provisioning via Bicep template
- `AllowInternetOutbound` isolation mode configuration
- Agent creation and execution within the managed VNet
- Outbound internet connectivity from Agents (e.g., calling external APIs)
- Managed private endpoint auto-creation to associated Storage account
- Verification that the managed network is active via Azure REST API

### Minimum Required Components

| Component | Details |
|---|---|
| Foundry Resource | With managed VNet isolation set to `AllowInternetOutbound` |
| Foundry Project | For creating and testing Agents |
| Azure Storage Account | Auto-provisioned or BYO, with managed PE from the managed VNet |
| Azure Cosmos DB | For Agent thread/state persistence |
| Azure AI Search | For vector indexes and RAG scenarios |
| Preview Feature Registration | `AI.ManagedVnetPreview` flag enabled on subscription |

### Diagram

```mermaid
flowchart TB
    subgraph Foundry Managed Virtual Network
        Agent[Agent Compute]
        MPE_STG["Managed PE<br/>→ Storage"]
    end

    subgraph Customer Resources
        STG[Azure Storage<br/>Account]
        COSMOS[Azure Cosmos DB]
        SEARCH[Azure AI Search]
    end

    Agent --> MPE_STG -- "Private Link" --> STG
    Agent -. "Outbound rules<br/>needed for PE" .-> COSMOS
    Agent -. "Outbound rules<br/>needed for PE" .-> SEARCH

    Agent -- "✅ Internet<br/>Outbound Allowed" --> Internet((Internet))

    Foundry[Foundry Resource] -.-> |provisions| Foundry Managed Virtual Network

    style Agent fill:#cef,stroke:#09c
    style MPE_STG fill:#cef,stroke:#09c
    style Internet fill:#efe,stroke:#0a0
    style Foundry fill:#eef,stroke:#66c
```

### Test Steps

1. Register the `AI.ManagedVnetPreview` feature flag on the subscription and wait for approval.
2. Deploy the Foundry resource using the `18-managed-virtual-network-preview` Bicep template with `IsolationMode = AllowInternetOutbound`.
3. Verify the managed VNet is provisioned via `az rest --method GET` against the `managedNetworks/default` endpoint.
4. List managed private endpoints and confirm the Storage account PE exists.
5. Create a basic Agent in the Foundry project — verify it executes successfully.
6. Test that the Agent can reach an external API endpoint (e.g., `https://httpbin.org/get`).

---

## Scenario 4 — Managed Virtual Network — Allow Only Approved Outbound

### Description

Enable the managed virtual network in **Allow Only Approved Outbound** mode. This is the most restrictive configuration: outbound traffic is limited to explicitly approved destinations — Azure service tags, private endpoints, and optional FQDN rules (ports 80/443) enforced via a managed Azure Firewall. This mode is designed for regulated workloads requiring strict data exfiltration prevention.

### Functionality Under Test

- `AllowOnlyApprovedOutbound` isolation mode configuration
- Managed Azure Firewall auto-provisioning (when FQDN rules are added)
- Firewall SKU selection (Standard vs. Basic)
- Service tag–based outbound rules (e.g., `AzureActiveDirectory`)
- FQDN outbound rules for specific external destinations
- Private endpoint outbound rules to Azure services (Storage, Cosmos DB, AI Search)
- Confirmation that unauthorized outbound destinations are blocked
- Agent execution within the restricted managed VNet

### Minimum Required Components

| Component | Details |
|---|---|
| Foundry Resource | With managed VNet isolation set to `AllowOnlyApprovedOutbound` |
| Foundry Project | For creating and testing Agents |
| Azure Storage Account | With managed PE from the managed VNet |
| Azure Cosmos DB | With managed PE from the managed VNet |
| Azure AI Search | With managed PE from the managed VNet |
| Preview Feature Registration | `AI.ManagedVnetPreview` flag enabled on subscription |
| *(Optional)* FQDN Rule | To allow specific external endpoints (triggers managed Firewall) |

### Diagram

```mermaid
flowchart TB
    subgraph Foundry Managed Virtual Network
        Agent[Agent Compute]
        MPE_STG["Managed PE → Storage"]
        MPE_CDB["Managed PE → Cosmos DB"]
        MPE_SRCH["Managed PE → AI Search"]
        FW[Managed Azure Firewall<br/>FQDN Rules · Service Tags]
    end

    subgraph Customer Resources
        STG[Azure Storage]
        COSMOS[Azure Cosmos DB]
        SEARCH[Azure AI Search]
    end

    Agent --> MPE_STG -- "Private Link" --> STG
    Agent --> MPE_CDB -- "Private Link" --> COSMOS
    Agent --> MPE_SRCH -- "Private Link" --> SEARCH

    Agent -- "FQDN Rule<br/>(ports 80, 443)" --> FW
    FW -- "✅ Approved" --> Approved[Approved<br/>Destinations]
    FW -. "❌ Blocked" .-> Blocked[Unapproved<br/>Destinations]

    Agent -. "❌ Direct internet<br/>blocked" .-> Internet((Internet))

    style FW fill:#fcf,stroke:#909
    style Blocked fill:#fee,stroke:#c00
    style Internet fill:#fee,stroke:#c00
    style Approved fill:#efe,stroke:#0a0
    style Agent fill:#cef,stroke:#09c
```

### Test Steps

1. Deploy the Foundry resource with `IsolationMode = AllowOnlyApprovedOutbound`.
2. Create managed PE outbound rules to Storage, Cosmos DB, and AI Search using the Azure CLI.
3. *(Optional)* Add an FQDN outbound rule (e.g., `api.example.com`) — confirm the managed Firewall is provisioned.
4. Create an Agent and test connectivity to the approved Azure services — verify it succeeds.
5. From the Agent, attempt to reach an unapproved external endpoint — confirm it is **blocked**.
6. Verify the Firewall SKU and review outbound rules via `az rest`.

---

## Scenario 5 — Managed Private Endpoints to Dependent Services

### Description

Create and manage **managed private endpoints** from the Foundry managed virtual network to all required dependent Azure services — Azure Storage, Azure Cosmos DB, Azure AI Search, and optionally Azure Key Vault. This scenario validates the complete outbound rule lifecycle: creation, approval, verification, and connectivity testing for each service.

### Functionality Under Test

- Managed PE creation via Azure CLI (`az rest --method PUT`)
- PE approval workflow (auto-approval with `Azure AI Enterprise Network Connection Approver` role)
- Managed identity permissions on target resources
- Private Link connectivity to each dependent service type:
  - Storage (`blob` sub-resource)
  - Cosmos DB (`Sql` sub-resource)
  - AI Search (`searchService` sub-resource)
  - Key Vault (`vault` sub-resource)
- Outbound rule listing and status verification

### Minimum Required Components

| Component | Details |
|---|---|
| Foundry Resource | With managed VNet isolation enabled (either outbound mode) |
| Azure Storage Account | Public access **disabled**; target for managed PE |
| Azure Cosmos DB | Public access **disabled**; target for managed PE |
| Azure AI Search | Public access **disabled**; target for managed PE |
| Azure Key Vault | *(Optional)* Public access **disabled**; target for managed PE |
| RBAC Assignment | `Azure AI Enterprise Network Connection Approver` on target resources |

### Diagram

```mermaid
flowchart LR
    subgraph Foundry Managed Virtual Network
        Agent[Agent Compute]
        MPE1["Managed PE<br/>→ blob"]
        MPE2["Managed PE<br/>→ Sql"]
        MPE3["Managed PE<br/>→ searchService"]
        MPE4["Managed PE<br/>→ vault"]
    end

    subgraph Private Azure Services
        STG["Azure Storage<br/>(Public: Disabled)"]
        COSMOS["Azure Cosmos DB<br/>(Public: Disabled)"]
        SEARCH["Azure AI Search<br/>(Public: Disabled)"]
        KV["Azure Key Vault<br/>(Public: Disabled)"]
    end

    Agent --> MPE1 -- "Private Link" --> STG
    Agent --> MPE2 -- "Private Link" --> COSMOS
    Agent --> MPE3 -- "Private Link" --> SEARCH
    Agent --> MPE4 -- "Private Link" --> KV

    Internet((Public Internet)) -. "❌ Blocked" .-> STG
    Internet -. "❌ Blocked" .-> COSMOS

    style Internet fill:#fee,stroke:#c00
    style MPE1 fill:#cef,stroke:#09c
    style MPE2 fill:#cef,stroke:#09c
    style MPE3 fill:#cef,stroke:#09c
    style MPE4 fill:#cef,stroke:#09c
    style STG fill:#ffe,stroke:#cc0
    style COSMOS fill:#ffe,stroke:#cc0
    style SEARCH fill:#ffe,stroke:#cc0
    style KV fill:#ffe,stroke:#cc0
```

### Test Steps

1. Ensure the Foundry resource's managed identity has the `Azure AI Enterprise Network Connection Approver` role on all target resources.
2. Create a managed PE outbound rule for Azure Storage (sub-resource: `blob`) via `az rest --method PUT`.
3. Create a managed PE outbound rule for Cosmos DB (sub-resource: `Sql`).
4. Create a managed PE outbound rule for AI Search (sub-resource: `searchService`).
5. *(Optional)* Create a managed PE outbound rule for Key Vault (sub-resource: `vault`).
6. List all outbound rules and confirm each PE status is `Approved`.
7. Create an Agent that reads/writes to Storage, queries Cosmos DB, and searches AI Search — verify all connections succeed over private link.

---

## Scenario 6 — BYO Virtual Network with VNet Injection (Agent Service)

### Description

Deploy a Foundry resource using a **customer-managed (BYO) virtual network** with **VNet injection** for the Agent Service. Instead of relying on the managed VNet, you provision your own VNet with dedicated subnets: one delegated to `Microsoft.App/environments` for Agent compute injection, and another for private endpoints to dependent services. This approach gives full control over network topology, routing, NSGs, and DNS.

### Functionality Under Test

- BYO VNet deployment with at least two subnets (Agent + PE)
- Subnet delegation to `Microsoft.App/environments` (minimum /27)
- Private endpoints from customer VNet to Storage, Cosmos DB, AI Search
- Private DNS zone configuration for all dependent services
- Agent Service VNet injection during Foundry resource creation
- Agent execution within the customer-managed network
- NSG rules validation on Agent and PE subnets

### Minimum Required Components

| Component | Details |
|---|---|
| Azure Virtual Network | With at least: `snet-agent` (/27+), `snet-pe`, `snet-bastion` |
| Subnet Delegation | `snet-agent` delegated to `Microsoft.App/environments` |
| Foundry Resource + Project | With VNet injection pointing to `snet-agent` |
| Azure Storage Account | With PE in `snet-pe`; public access **disabled** |
| Azure Cosmos DB | With PE in `snet-pe`; public access **disabled** |
| Azure AI Search | With PE in `snet-pe`; public access **disabled** |
| Private DNS Zones | For Storage, Cosmos DB, AI Search (linked to VNet) |
| Test VM / Azure Bastion | In the VNet to test inbound access |
| NAT Gateway | For controlled outbound internet from the VNet |

### Diagram

```mermaid
flowchart TB
    subgraph Customer VNet - 10.0.0.0/16
        subgraph snet-agent - 10.0.1.0/27
            Agent["Agent Compute<br/>(VNet Injected)"]
        end
        subgraph snet-pe - 10.0.2.0/24
            PE_STG["PE → Storage"]
            PE_CDB["PE → Cosmos DB"]
            PE_SRCH["PE → AI Search"]
            PE_FND["PE → Foundry"]
        end
        subgraph snet-bastion - 10.0.3.0/26
            Bastion[Azure Bastion]
            VM[Test VM]
        end
        NAT[NAT Gateway]
        DNS["Private DNS Zones<br/>Storage · Cosmos · Search · Foundry"]
    end

    subgraph Private Azure Services
        STG[Azure Storage]
        COSMOS[Azure Cosmos DB]
        SEARCH[Azure AI Search]
    end

    Foundry[Foundry Resource] -- "VNet Injection" --> Agent

    Agent --> PE_STG -- "Private Link" --> STG
    Agent --> PE_CDB -- "Private Link" --> COSMOS
    Agent --> PE_SRCH -- "Private Link" --> SEARCH

    VM --> Bastion
    VM --> PE_FND -- "Private Link" --> Foundry

    snet-agent --- NAT -- "Controlled<br/>Outbound" --> Internet((Internet))

    style Agent fill:#cef,stroke:#09c
    style PE_STG fill:#cef,stroke:#09c
    style PE_CDB fill:#cef,stroke:#09c
    style PE_SRCH fill:#cef,stroke:#09c
    style PE_FND fill:#cef,stroke:#09c
    style Foundry fill:#eef,stroke:#66c
    style NAT fill:#fcf,stroke:#909
```

### Test Steps

1. Deploy a VNet with subnets: `snet-agent` (delegated to `Microsoft.App/environments`, /27), `snet-pe`, `snet-bastion`.
2. Deploy dependent services (Storage, Cosmos DB, AI Search) with public access **disabled**.
3. Create private endpoints for each service in `snet-pe` and configure private DNS zones.
4. Deploy the Foundry resource with VNet injection pointing to `snet-agent` and a PE in `snet-pe`.
5. Create a test Agent — verify it runs within the VNet-injected compute and can reach all dependent services via private endpoints.
6. From the test VM (via Bastion), verify inbound access to the Foundry portal through the PE.
7. Validate NSG rules are correctly applied on all subnets.

---

## Scenario 7 — Hub-and-Spoke with Azure Firewall for Egress Control

### Description

Deploy a **hub-and-spoke** network architecture where the hub VNet contains an Azure Firewall for centralized egress inspection, and the spoke VNet hosts the Foundry resource with BYO VNet injection. VNet peering connects hub and spoke. All outbound traffic from the Foundry Agent subnet is routed through the hub firewall via user-defined routes (UDRs), enabling fine-grained control over egress traffic.

### Functionality Under Test

- Hub-and-spoke VNet topology with VNet peering
- Azure Firewall deployment in the hub VNet
- User-defined routes (UDR) on the Agent subnet to force traffic through the Firewall
- Firewall application rules and network rules for Foundry dependencies
- Agent outbound traffic inspection and filtering
- Split between private link traffic (stays within VNet) and internet-bound traffic (through Firewall)

### Minimum Required Components

| Component | Details |
|---|---|
| Hub VNet | With `AzureFirewallSubnet` (/26 minimum) |
| Azure Firewall | Standard or Premium SKU |
| Spoke VNet | With `snet-agent`, `snet-pe`, `snet-bastion` |
| VNet Peering | Between hub and spoke (bidirectional) |
| Route Table (UDR) | On `snet-agent` with default route → Firewall private IP |
| Foundry Resource + Project | With VNet injection in the spoke |
| Private Endpoints | In spoke `snet-pe` for all dependent services |
| Firewall Rules | Application rules for required FQDNs, network rules for service tags |

### Diagram

```mermaid
flowchart TB
    subgraph Hub VNet - 10.0.0.0/16
        FW[Azure Firewall<br/>10.0.1.4]
        FW_Subnet["AzureFirewallSubnet<br/>10.0.1.0/26"]
    end

    subgraph Spoke VNet - 10.1.0.0/16
        subgraph snet-agent - 10.1.1.0/27
            Agent["Agent Compute<br/>(VNet Injected)"]
            UDR["UDR: 0.0.0.0/0<br/>→ 10.0.1.4"]
        end
        subgraph snet-pe - 10.1.2.0/24
            PE["Private Endpoints<br/>Storage · Cosmos · Search"]
        end
    end

    Hub VNet <-- "VNet Peering" --> Spoke VNet

    Agent -- "Internet traffic<br/>via UDR" --> FW
    FW -- "✅ Approved" --> Internet((Internet))
    FW -. "❌ Denied" .-> Blocked[Unapproved<br/>Destinations]

    Agent -- "Private Link<br/>(stays in VNet)" --> PE
    PE --> Services[Azure PaaS<br/>Services]

    style FW fill:#fcf,stroke:#909
    style Agent fill:#cef,stroke:#09c
    style PE fill:#cef,stroke:#09c
    style Blocked fill:#fee,stroke:#c00
    style Internet fill:#efe,stroke:#0a0
```

### Test Steps

1. Deploy the hub VNet with an Azure Firewall and the spoke VNet with Agent, PE, and Bastion subnets.
2. Establish VNet peering between hub and spoke (bidirectional, allow forwarded traffic).
3. Create a route table with `0.0.0.0/0 → Firewall private IP` and associate it with `snet-agent`.
4. Configure Firewall application rules for required Foundry FQDNs and network rules for service tags (`AzureActiveDirectory`, etc.).
5. Deploy the Foundry resource with VNet injection in the spoke.
6. Create an Agent and test connectivity — verify outbound traffic flows through the Firewall (check Firewall logs).
7. Verify that private link traffic to Azure services does **not** route through the Firewall.
8. Block an outbound destination in the Firewall and confirm the Agent cannot reach it.

---

## Scenario 8 — Agent Tools with Network Isolation (Private MCP)

### Description

Test the behavior of **Agent tools** in a network-isolated Foundry environment, focusing on **private MCP (Model Context Protocol) tools** that route traffic through the customer VNet subnet. Some tools use the Microsoft backbone network (Code Interpreter, Function Calling), some use public endpoints (Bing Grounding), and private MCP tools route through the VNet. This scenario validates which tools work in isolation and how traffic flows for each category.

### Functionality Under Test

- Private MCP tool connectivity through the customer VNet
- Azure AI Search tool access via private endpoint
- Code Interpreter and Function Calling over Microsoft backbone
- Bing Grounding and Websearch over public endpoints
- Tool behavior when outbound internet is restricted
- Unsupported tool behavior in network-isolated environments (File Search, OpenAPI, etc.)

### Minimum Required Components

| Component | Details |
|---|---|
| Foundry Resource + Project | With VNet injection or managed VNet (network isolated) |
| Agent with MCP Tool | Configured to use a private MCP server |
| Azure AI Search | With PE in the VNet for search tool |
| Private MCP Server | Deployed within the customer VNet or reachable via PE |
| Agent with Code Interpreter | To validate Microsoft backbone connectivity |
| Agent with Bing Grounding | To validate public endpoint behavior |

### Diagram

```mermaid
flowchart LR
    subgraph Foundry - Network Isolated
        Agent[Agent]
        MCP_Tool[MCP Tool]
        Search_Tool[AI Search Tool]
        CodeInt[Code Interpreter]
        Bing[Bing Grounding]
    end

    subgraph Customer VNet
        MCP_Server[Private MCP<br/>Server]
        PE_SRCH[PE → AI Search]
    end

    Agent --> MCP_Tool -- "Through VNet<br/>Subnet" --> MCP_Server
    Agent --> Search_Tool -- "Through PE" --> PE_SRCH --> SEARCH[Azure AI Search]

    Agent --> CodeInt -- "Microsoft<br/>Backbone" --> MSFT[Microsoft<br/>Infrastructure]
    Agent --> Bing -- "Public<br/>Endpoint" --> BingAPI[Bing API]

    Agent -. "❌ Not Supported" .-> FileSearch[File Search]
    Agent -. "❌ Not Supported" .-> OpenAPI[OpenAPI Tool]

    style MCP_Server fill:#efe,stroke:#0a0
    style PE_SRCH fill:#cef,stroke:#09c
    style MSFT fill:#eef,stroke:#66c
    style BingAPI fill:#ffe,stroke:#cc0
    style FileSearch fill:#fee,stroke:#c00
    style OpenAPI fill:#fee,stroke:#c00
```

### Test Steps

1. Deploy a network-isolated Foundry resource with BYO VNet injection.
2. Deploy a private MCP server within the customer VNet.
3. Create an Agent with a private MCP tool — verify it connects successfully through the VNet subnet.
4. Create an Agent with Azure AI Search tool — verify it connects via the private endpoint.
5. Create an Agent with Code Interpreter — verify it works over the Microsoft backbone (no PE required).
6. Create an Agent with Bing Grounding — verify it works over the public endpoint (ensure your network allows it).
7. Attempt to use an unsupported tool (e.g., File Search) — confirm it fails gracefully.
8. *(Optional)* Restrict outbound internet and verify that Bing Grounding and Websearch no longer function.

---

## Scenario 9 — On-Premises Access via VPN Gateway

### Description

Connect an on-premises network to the Azure VNet hosting the Foundry resource using a **site-to-site VPN Gateway**. On-premises users access the Foundry portal and APIs through the VPN tunnel and the private endpoint. DNS resolution from on-premises is configured to forward `privatelink` queries to Azure DNS (168.63.129.16) through a DNS forwarder in the VNet.

### Functionality Under Test

- Azure VPN Gateway deployment (site-to-site)
- VPN tunnel establishment between on-premises and Azure
- DNS forwarding for `privatelink` zones from on-premises DNS to Azure DNS
- Foundry access from on-premises clients through PE + VPN
- Private IP resolution from on-premises workstations
- Latency and connectivity validation over the VPN path

### Minimum Required Components

| Component | Details |
|---|---|
| Azure VPN Gateway | In `GatewaySubnet` of the VNet |
| Local Network Gateway | Representing the on-premises VPN device |
| VPN Connection | Site-to-site IPsec/IKEv2 tunnel |
| On-Premises VPN Device | Compatible with Azure S2S VPN |
| Foundry Resource + Project | With PE in the VNet; public access **disabled** |
| DNS Forwarder | VM or Azure DNS Private Resolver in the VNet |
| Private DNS Zones | Linked to the VNet for `privatelink` resolution |

### Diagram

```mermaid
flowchart LR
    subgraph On-Premises Network
        User[On-Prem User]
        DNS_OnPrem[On-Prem DNS]
        VPN_Device[VPN Device]
    end

    subgraph Azure VNet - 10.0.0.0/16
        VPN_GW[VPN Gateway]
        DNS_Fwd["DNS Forwarder /<br/>Private Resolver"]
        PE["PE → Foundry"]
        PDNS["Private DNS Zone<br/>privatelink.cognitiveservices.azure.com"]
    end

    Foundry[Foundry Resource]

    User -- "DNS query" --> DNS_OnPrem
    DNS_OnPrem -- "Forward privatelink.*<br/>→ 168.63.129.16" --> DNS_Fwd
    DNS_Fwd --> PDNS

    VPN_Device <== "S2S VPN<br/>IPsec Tunnel" ==> VPN_GW

    User -- "HTTPS (over VPN)" --> VPN_GW
    VPN_GW --> PE -- "Private Link" --> Foundry

    style VPN_GW fill:#fcf,stroke:#909
    style PE fill:#cef,stroke:#09c
    style Foundry fill:#efe,stroke:#0a0
    style DNS_Fwd fill:#eef,stroke:#66c
```

### Test Steps

1. Deploy a VPN Gateway in the `GatewaySubnet` of the VNet.
2. Configure the local network gateway and establish a site-to-site VPN connection.
3. Deploy or configure a DNS forwarder in the VNet (or use Azure DNS Private Resolver) to handle `privatelink.*` queries.
4. Configure on-premises DNS to forward `privatelink.*` domains to the Azure DNS forwarder.
5. From an on-premises workstation, run `nslookup <foundry-endpoint>` — verify it resolves to the private IP.
6. Access the Foundry portal from the on-premises workstation through the VPN — verify connectivity.
7. Measure latency and confirm stable operation over the VPN path.

---

## Scenario 10 — On-Premises Access via Application Gateway

### Description

Use an **Azure Application Gateway** as a reverse proxy to enable Foundry Agents to access on-premises resources securely. The Application Gateway is deployed in the customer VNet with a backend pool pointing to on-premises servers (reachable via VPN/ExpressRoute). A **managed private endpoint** from the Foundry managed VNet targets the Application Gateway, allowing Agents to reach on-premises databases, APIs, or services without exposing them to the internet. This supports both L4 and L7 traffic patterns.

### Functionality Under Test

- Azure Application Gateway deployment with backend pools pointing to on-premises
- Managed private endpoint from Foundry managed VNet to Application Gateway
- L4 and L7 traffic routing through Application Gateway to on-premises
- VPN or ExpressRoute connectivity between VNet and on-premises
- Agent connectivity to on-premises resources through the App GW + MPE chain

### Minimum Required Components

| Component | Details |
|---|---|
| Azure Application Gateway | V2 SKU, in a dedicated subnet |
| Backend Pool | Pointing to on-premises server(s) via VPN/ExpressRoute |
| VPN Gateway or ExpressRoute | For connectivity to on-premises |
| Foundry Resource | With managed VNet isolation enabled |
| Managed Private Endpoint | Targeting the Application Gateway |
| On-Premises Resource | Database, API, or service to access from Agents |

### Diagram

```mermaid
flowchart LR
    subgraph Foundry Managed VNet
        Agent[Agent Compute]
        MPE["Managed PE<br/>→ App Gateway"]
    end

    subgraph Customer VNet - 10.0.0.0/16
        AppGW["Application Gateway<br/>(L4 / L7)"]
        VPN_GW[VPN Gateway]
    end

    subgraph On-Premises Network
        DB[(On-Prem Database)]
        API[On-Prem API Server]
    end

    Agent --> MPE -- "Private Link" --> AppGW
    AppGW -- "Backend Pool<br/>Routes to On-Prem" --> VPN_GW
    VPN_GW <== "VPN / ExpressRoute" ==> DB
    VPN_GW <== "VPN / ExpressRoute" ==> API

    style MPE fill:#cef,stroke:#09c
    style AppGW fill:#fcf,stroke:#909
    style DB fill:#ffe,stroke:#cc0
    style API fill:#ffe,stroke:#cc0
    style VPN_GW fill:#fcf,stroke:#909
```

### Test Steps

1. Deploy an Application Gateway (V2) in the customer VNet with a backend pool targeting on-premises server IP(s).
2. Establish VPN or ExpressRoute connectivity between the VNet and on-premises network.
3. Configure health probes and backend HTTP settings on the Application Gateway.
4. From the Foundry managed VNet, create a managed PE outbound rule targeting the Application Gateway.
5. Create an Agent that calls the on-premises API through the Application Gateway — verify end-to-end connectivity.
6. Validate both L4 (TCP pass-through) and L7 (HTTP routing) traffic patterns.

---

## Scenario 11 — DNS Resolution Validation for Private Endpoints

### Description

Verify that **private DNS zones** are correctly configured for the Foundry resource and all dependent services so that FQDNs resolve to **private IPs** from within the VNet and to **public IPs** from outside. This is a foundational test that underpins all private endpoint scenarios in this document.

### Functionality Under Test

- Private DNS zone creation for each `privatelink.*` domain
- VNet link for each private DNS zone
- CNAME → A record chain for private endpoint resolution
- Split-horizon DNS behavior (private vs. public resolution)
- Resolution from inside the VNet (should return private IPs)
- Resolution from outside the VNet (should return public IPs)
- Custom DNS server forwarding to Azure DNS (168.63.129.16)

### Minimum Required Components

| Component | Details |
|---|---|
| Private DNS Zones | `privatelink.cognitiveservices.azure.com`, `privatelink.blob.core.windows.net`, `privatelink.documents.azure.com`, `privatelink.search.windows.net`, `privatelink.vaultcore.azure.net` |
| Azure Virtual Network | Linked to all private DNS zones |
| Private Endpoints | At least one PE per service (Foundry, Storage, Cosmos DB, AI Search, Key Vault) |
| Test VM (inside VNet) | To run `nslookup` / `Resolve-DnsName` |
| Test Machine (outside VNet) | To compare public DNS resolution |

### Diagram

```mermaid
flowchart TB
    subgraph Inside VNet
        VM_IN[Test VM]
        PDNS_Foundry["Private DNS Zone<br/>privatelink.cognitiveservices.azure.com"]
        PDNS_Blob["Private DNS Zone<br/>privatelink.blob.core.windows.net"]
        PDNS_Cosmos["Private DNS Zone<br/>privatelink.documents.azure.com"]
        PDNS_Search["Private DNS Zone<br/>privatelink.search.windows.net"]
        PDNS_KV["Private DNS Zone<br/>privatelink.vaultcore.azure.net"]
        PE["Private Endpoints<br/>10.0.2.4 – 10.0.2.8"]
    end

    subgraph Outside VNet
        VM_OUT[External Machine]
    end

    VM_IN -- "nslookup foundry-endpoint<br/>→ 10.0.2.4 ✅" --> PDNS_Foundry --> PE
    VM_IN -- "nslookup storage-endpoint<br/>→ 10.0.2.5 ✅" --> PDNS_Blob --> PE
    VM_IN -- "nslookup cosmos-endpoint<br/>→ 10.0.2.6 ✅" --> PDNS_Cosmos --> PE
    VM_IN -- "nslookup search-endpoint<br/>→ 10.0.2.7 ✅" --> PDNS_Search --> PE
    VM_IN -- "nslookup kv-endpoint<br/>→ 10.0.2.8 ✅" --> PDNS_KV --> PE

    VM_OUT -- "nslookup *.cognitiveservices.azure.com<br/>→ Public IP" --> PublicDNS[Azure Public DNS]

    style PE fill:#cef,stroke:#09c
    style PDNS_Foundry fill:#eef,stroke:#66c
    style PDNS_Blob fill:#eef,stroke:#66c
    style PDNS_Cosmos fill:#eef,stroke:#66c
    style PDNS_Search fill:#eef,stroke:#66c
    style PDNS_KV fill:#eef,stroke:#66c
```

### Expected Results

| Query Source | FQDN | Expected Resolution |
|---|---|---|
| Inside VNet | `<account>.cognitiveservices.azure.com` | Private IP (e.g., `10.0.2.4`) |
| Inside VNet | `<storage>.blob.core.windows.net` | Private IP (e.g., `10.0.2.5`) |
| Inside VNet | `<cosmos>.documents.azure.com` | Private IP (e.g., `10.0.2.6`) |
| Inside VNet | `<search>.search.windows.net` | Private IP (e.g., `10.0.2.7`) |
| Inside VNet | `<vault>.vault.azure.net` | Private IP (e.g., `10.0.2.8`) |
| Outside VNet | All of the above | Public IP |

### Test Steps

1. Deploy all private DNS zones and link them to the VNet.
2. Create private endpoints for each service — confirm DNS A records are auto-created in each zone.
3. From the test VM inside the VNet, run `Resolve-DnsName <fqdn>` for each service — verify private IP resolution.
4. From a machine outside the VNet, run the same DNS queries — verify public IP resolution.
5. *(Optional)* If using a custom DNS server, verify that forwarding to `168.63.129.16` works correctly.
6. Test connectivity on port 443 from the test VM to each private IP using `Test-NetConnection`.

---

## Scenario 12 — Trusted Azure Services Access with Network Rules

### Description

When the Foundry resource restricts network access (public access disabled or selected networks), certain **trusted Azure services** can still access it through a network rule exception using managed identity. This scenario validates that trusted services (e.g., Azure AI Search, Azure Machine Learning) can authenticate and access the Foundry resource while untrusted services are blocked.

### Functionality Under Test

- Trusted Azure service exception configuration on the Foundry resource
- Managed identity authentication from trusted services
- `Microsoft.CognitiveServices`, `Microsoft.Search`, `Microsoft.MachineLearningServices` as trusted providers
- RBAC role assignments for trusted service managed identities
- Access verification from trusted services (should succeed)
- Access verification from non-trusted services (should be denied)

### Minimum Required Components

| Component | Details |
|---|---|
| Foundry Resource + Project | With network restrictions enabled |
| Azure AI Search | Configured as a trusted service with managed identity |
| Azure Machine Learning | *(Optional)* Configured as a trusted service |
| RBAC Role Assignments | Appropriate roles for each trusted service's managed identity |
| Non-Trusted Service | Any Azure service **not** in the trusted list, for negative testing |

### Diagram

```mermaid
flowchart LR
    subgraph Trusted Azure Services
        SEARCH[Azure AI Search<br/>Managed Identity]
        AML[Azure Machine Learning<br/>Managed Identity]
    end

    subgraph Non-Trusted Services
        OTHER[Other Azure Service<br/>No Exception]
    end

    Foundry[Foundry Resource<br/>Network Restricted]

    SEARCH -- "✅ Trusted Service<br/>Exception + MI Auth" --> Foundry
    AML -- "✅ Trusted Service<br/>Exception + MI Auth" --> Foundry
    OTHER -. "❌ Denied<br/>(Not Trusted)" .-> Foundry

    Internet((Public Internet)) -. "❌ Blocked" .-> Foundry

    style SEARCH fill:#efe,stroke:#0a0
    style AML fill:#efe,stroke:#0a0
    style OTHER fill:#fee,stroke:#c00
    style Internet fill:#fee,stroke:#c00
    style Foundry fill:#eef,stroke:#66c
```

### Test Steps

1. Deploy a Foundry resource with network restrictions (public access disabled or selected networks).
2. Enable the trusted Azure services exception on the Foundry resource networking configuration.
3. Deploy Azure AI Search with a system-assigned managed identity and assign appropriate RBAC roles on the Foundry resource.
4. From AI Search, attempt to access the Foundry resource using managed identity — verify access succeeds.
5. *(Optional)* Repeat with Azure Machine Learning as another trusted service.
6. Attempt access from a non-trusted Azure service — confirm it is denied.
7. Verify that the trusted service exception does **not** open access to the public internet.

---

## Summary Matrix

| # | Scenario | Direction | Key Feature | Managed VNet | BYO VNet |
|---|---|---|---|---|---|
| 1 | PE for Inbound Access (PNA Disabled) | Inbound | Private Endpoint + DNS | — | ✅ |
| 2 | Selected Networks / IP Filtering | Inbound | IP allowlist + VNet rules | — | ✅ |
| 3 | Managed VNet — Internet Outbound | Outbound | Managed VNet (permissive) | ✅ | — |
| 4 | Managed VNet — Approved Outbound Only | Outbound | Managed VNet + Firewall | ✅ | — |
| 5 | Managed PE to Dependent Services | Outbound | MPE lifecycle (Storage, Cosmos, Search) | ✅ | — |
| 6 | BYO VNet with VNet Injection | Outbound | Custom VNet + Agent injection | — | ✅ |
| 7 | Hub-and-Spoke + Azure Firewall | Outbound | Centralized egress control | — | ✅ |
| 8 | Agent Tools with Network Isolation | Outbound | Private MCP + tool matrix | ✅ | ✅ |
| 9 | On-Premises via VPN Gateway | Hybrid | S2S VPN + PE + DNS forwarding | — | ✅ |
| 10 | On-Premises via Application Gateway | Hybrid | App GW + MPE (L4/L7) | ✅ | — |
| 11 | DNS Resolution Validation | Infra | Split-horizon DNS for all services | ✅ | ✅ |
| 12 | Trusted Azure Services Access | Infra | Managed identity + exception | ✅ | ✅ |

---

## Test Lab Infrastructure Requirements

The following Azure resources are needed to cover all scenarios. Not all resources are required for every scenario — deploy incrementally based on which scenarios you're testing.

### Core Resources (All Scenarios)

| Resource | Purpose |
|---|---|
| Foundry Resource + Project | Central resource under test |
| Azure Storage Account | Agent file storage; PE target |
| Azure Cosmos DB | Agent thread/state persistence; PE target |
| Azure AI Search | Vector indexes and RAG; PE target |
| Azure Key Vault | Secret management; PE target |
| Log Analytics Workspace | Monitoring and diagnostics |

### Networking Resources

| Resource | Scenarios |
|---|---|
| VNet (spoke) with 3+ subnets | 1, 2, 6, 7, 8, 9, 11 |
| VNet (hub) with Firewall subnet | 7 |
| VNet Peering (hub ↔ spoke) | 7 |
| NAT Gateway | 6, 7 |
| Azure Bastion + Test VM | 1, 2, 6, 7, 8, 9, 11 |
| Private Endpoints (5+ services) | 1, 5, 6, 7, 8, 9, 11 |
| Private DNS Zones (5 zones) | 1, 5, 6, 7, 9, 11 |
| Azure Firewall | 7 |
| VPN Gateway + Local Network GW | 9 |
| Application Gateway | 10 |
| Route Table (UDR) | 7 |
