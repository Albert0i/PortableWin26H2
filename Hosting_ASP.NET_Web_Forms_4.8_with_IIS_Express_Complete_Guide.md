# Hosting ASP.NET Web Forms 4.8 with IIS Express on Windows 11

*A practical development and LAN-testing guide based on the `VM-W11-Alberto` demonstration*

## Introduction

ASP.NET Web Forms remains relevant when maintaining established business applications written in C# or VB.NET. A Web Forms project commonly contains `.aspx` pages, code-behind files, `Web.config`, compiled assemblies in `bin`, and possibly third-party or 32-bit Windows dependencies. These applications target the traditional .NET Framework, not ASP.NET Core, and therefore require an appropriate Windows ASP.NET host.

This guide shows how to run a sample Web Forms application under **IIS Express 10** on Windows 11, using a custom `D:\applicationhost.config`, and then allow another computer on the same trusted network to browse it. The example reflects a working configuration:

- Windows computer: `VM-W11-Alberto`
- Website: `Demo`
- Physical directory: `D:\Container2025\Demo\Demo`
- Port: `8888`
- Application pool: `Clr4IntegratedAppPool`
- Local URL: `http://localhost:8888/Default.aspx`
- Hostname URL: `http://VM-W11-Alberto:8888/Default.aspx`

The hostname, account and paths are examples from this particular environment. Adapt them for another computer. **IIS Express is a development/test server, not a recommended production host.**

```mermaid
flowchart LR
  A[Remote Windows or Linux browser] -->|HTTP :8888 over LAN| B[Windows 11 VM: VM-W11-Alberto]
  B --> C[IIS Express 10]
  C --> D[Demo: ASP.NET Web Forms 4.8]
  D --> E[Default.aspx and compiled assemblies]
  F[Local browser] -->|localhost:8888| C
```

*Figure 1. Mermaid architecture diagram. Markdown viewers with Mermaid support render it as an illustration; otherwise the source remains readable. Actual reachability depends on firewall rules, DNS and virtual-network configuration.*

## 1. IIS versus IIS Express

**Internet Information Services (IIS)** is Microsoft's full Windows web-server platform. It is installed as an optional Windows feature or Windows Server role and is managed through IIS Manager, PowerShell and other administrative tools. It provides production-oriented capabilities such as Windows Process Activation Service (WAS), application pool lifecycle management, service startup, site administration, logging and authentication configuration.

**IIS Express** is a smaller, developer-oriented variant. It is distributed separately and is often installed alongside Visual Studio. It supports traditional ASP.NET, including Web Forms on .NET Framework 4.8, without requiring the full IIS role. A developer can start a site from Visual Studio or the command line, and IIS Express normally runs as an interactive user process.

| Topic | Full IIS | IIS Express |
|---|---|---|
| Primary purpose | Production and development | Development and testing |
| Delivery | Windows feature / Server role | Separate installer or Visual Studio component |
| ASP.NET Web Forms 4.8 | Yes | Yes |
| Classic ASP | Yes, with feature enabled | Supported |
| Application pools | Full administrative lifecycle | Development-oriented configuration |
| Process activation | WAS-managed | Usually user-started |
| Administrator access | Needed for many server operations | Often unnecessary for localhost development |
| LAN access | Normal server configuration | Requires additional URL permissions and firewall configuration |
| Linux native support | No | No |
| Recommended for production | Yes, appropriately configured | No |

Both servers depend on Windows components. Neither IIS nor IIS Express can be installed natively on Zorin OS or another Linux distribution. A Linux host can access an IIS Express website over the network, or run Windows in a virtual machine. Mono is not a drop-in, production-equivalent replacement for ASP.NET Framework 4.8, particularly for Windows-specific libraries and COM components.

### Choosing the right server

Choose **IIS Express** when developing a Web Forms application, debugging locally, or demonstrating it on a controlled LAN. Choose **full IIS** when you need an unattended service, robust application-pool recycling, centralized administration, formal deployment practices or a production environment. For an existing enterprise application with 32-bit native DLLs, full IIS is usually easier to operate consistently in production.

## 2. Prerequisites

Before proceeding, confirm the following:

1. A Windows 10/11 or supported Windows Server machine, in this example `VM-W11-Alberto`.
2. .NET Framework 4.8 installed and the application's ASP.NET dependencies available.
3. A working ASP.NET Web Forms website at `D:\Container2025\Demo\Demo`.
4. Permission to edit files on drive `D:`.
5. Administrative access **only for the URL reservation and firewall steps**.
6. Another computer on the same reachable network for the final test.

For a **Web Application Project**, build in Visual Studio so the code-behind assemblies exist under `bin`. A **Web Site Project** can use ASP.NET's dynamic compilation model, so its deployment layout differs. A typical compiled Web Application directory looks like this:

```text
D:\Container2025\Demo\Demo\
|-- Default.aspx
|-- Default.aspx.cs       (or Default.aspx.vb, in source tree)
|-- Web.config
|-- Global.asax           (if used)
|-- bin\
|   `-- Demo.dll
`-- Content\               (if used)
```

Check whether the site uses 32-bit native DLLs. Such dependencies require a compatible **32-bit worker process** and the corresponding 32-bit IIS Express executable. Merely setting a configuration attribute does not convert a 64-bit process into a 32-bit process.

## 3. Download and install IIS Express

Microsoft provides the standalone **IIS 10.0 Express** installer:

- [Microsoft IIS Express download](https://www.microsoft.com/en-us/download/details.aspx?id=48264)
- [Microsoft IIS Express overview](https://learn.microsoft.com/en-us/iis/extensions/introduction-to-iis-express/iis-express-overview)

Download the appropriate MSI for your Windows architecture, run it and follow the installer prompts. IIS Express may already be present if Visual Studio 2022 was installed with the web-development workload. Check before installing another copy:

```cmd
where /r "C:\Program Files\IIS Express" iisexpress.exe
where /r "C:\Program Files (x86)\IIS Express" iisexpress.exe
```

The 64-bit executable is commonly located at:

```text
C:\Program Files\IIS Express\iisexpress.exe
```

A 32-bit executable may be present under:

```text
C:\Program Files (x86)\IIS Express\iisexpress.exe
```

Check that the executable starts and displays its command-line help:

```cmd
"C:\Program Files\IIS Express\iisexpress.exe" /?
```

Do not confuse IIS Express with the full IIS Windows feature. Installing IIS Express does not install or configure the complete IIS server role. Also, IIS Express is not officially a portable, self-contained Linux-compatible server: copying its folder to another machine is not a supported substitute for installation and prerequisites.

## 4. First test: run the Web Forms directory directly

Before editing the global site configuration, establish a working baseline. Save this as `D:\iisexpress-basic.bat`:

```bat
@echo off
"C:\Program Files\IIS Express\iisexpress.exe" ^
 /path:"D:\Container2025\Demo\Demo" ^
 /port:8888
pause
```

Run the batch file, then browse to:

```text
http://localhost:8888/Default.aspx
```

The `/path` value must identify the **website directory**, not the `.aspx` file. This incorrect example will not configure the intended site:

```bat
/path:"D:\Container2025\Demo\Demo\Default.aspx"
```

If the page works, IIS Express and the application are broadly compatible. This baseline is especially useful when later troubleshooting XML configuration changes. Press `Q` in the IIS Express console to stop the process.

## 5. Prepare a custom applicationhost.config

IIS Express stores site, binding, application-pool, handler and native-module settings in `applicationhost.config`. A **minimal XML fragment is not a complete replacement** for this file: IIS Express also needs the original section registrations and module definitions.

For this demonstration, use the original installation template if it exists:

```text
C:\Program Files\IIS Express\AppServer\applicationhost.config
```

Alternatively, use an existing known-good user configuration, often found at:

```text
%USERPROFILE%\Documents\IISExpress\config\applicationhost.config
```

First preserve any earlier custom file:

```cmd
copy "D:\applicationhost.config" "D:\applicationhost.backup.config"
```

If the source exists, copy the vendor-provided template:

```cmd
copy "C:\Program Files\IIS Express\AppServer\applicationhost.config" "D:\applicationhost.config"
```

If the destination does not yet exist, the backup command is unnecessary. Confirm that the source file exists before copying. Open `D:\applicationhost.config` in Visual Studio Code or another XML-aware editor.

### Section declarations versus actual settings

Near the beginning, you will see declarations similar to:

```xml
<sectionGroup name="system.applicationHost">
  <section name="applicationPools" allowDefinition="AppHostOnly"
           overrideModeDefault="Deny" />
  <section name="sites" allowDefinition="AppHostOnly"
           overrideModeDefault="Deny" />
</sectionGroup>
```

**Do not insert an application pool or site here.** These entries merely declare which sections exist. Scroll farther down to the actual `<system.applicationHost>` element and its `<applicationPools>` and `<sites>` children.

## 6. Reuse the ASP.NET Framework 4.x application pool

The original configuration normally contains several application pools, including:

```xml
<add name="Clr4IntegratedAppPool"
     managedRuntimeVersion="v4.0"
     managedPipelineMode="Integrated"
     CLRConfigFile="%IIS_BIN%\config\templates\PersonalWebServer\aspnet.config"
     autoStart="true" />
```

The CLR runtime setting **`v4.0` is correct for .NET Framework 4.8**. The .NET Framework 4.x family uses CLR 4, so there is no `v4.8` application-pool runtime selection. `Integrated` is the normal pipeline mode for a modern Web Forms application unless legacy behavior requires otherwise.

In this example, reuse `Clr4IntegratedAppPool`; do not create an unnecessary duplicate pool. Leave the other default pools, such as `Clr4ClassicAppPool`, `Clr2IntegratedAppPool` and `IISExpressAppPool`, untouched.

For 32-bit dependencies, launch the 32-bit IIS Express executable. Test all native components, COM registrations and database providers in the chosen process architecture. For full IIS, the separate **Enable 32-Bit Applications** pool setting is relevant; do not assume it changes the bitness of a running 64-bit IIS Express executable.

## 7. Add the Demo site

Locate the actual `<sites>` element under `<system.applicationHost>`. Keep the existing `Development Web Site`, `<siteDefaults>`, `<applicationDefaults>` and `<virtualDirectoryDefaults>` elements. Insert this new site **before `<siteDefaults>`**, using an unused site ID:

```xml
<site name="Demo" id="100" serverAutoStart="true">
  <application path="/" applicationPool="Clr4IntegratedAppPool">
    <virtualDirectory path="/"
      physicalPath="D:\Container2025\Demo\Demo" />
  </application>
  <bindings>
    <binding protocol="http"
      bindingInformation="*:8888:localhost" />
  </bindings>
</site>
```

The key attributes are:

- **`name="Demo"`**: the site name supplied to the IIS Express `/site` argument.
- **`id="100"`**: an example unique site identifier; change it if already used.
- **`applicationPool`**: connects the site to the existing CLR 4 Integrated pool.
- **`physicalPath`**: points to the directory containing `Default.aspx` and `Web.config`.
- **`bindingInformation`**: specifies IP, port and host header in the form `IP:port:hostname`.

Do not remove the default native modules or handlers. In the actual working demonstration, replacing the entire file with an incomplete minimal configuration caused startup failure:

```text
Error loading global modules. hr = 80070490
Element not found.
```

Restoring the original configuration and editing only the site and pool entries resolved the issue.

## 8. Start the configured site

Create `D:\iisexpress.bat`:

```bat
@echo off
title IISExpress - Demo

"C:\Program Files\IIS Express\iisexpress.exe" ^
 /config:"D:\applicationhost.config" ^
 /site:"Demo" ^
 /trace:error

pause
```

Run the script. A successful startup resembles:

```text
Successfully registered URL "http://localhost:8888/"
Registration completed for site "Demo"
AppPool 'Clr4IntegratedAppPool' initialized
IIS Express is running.
Enter 'Q' to stop IIS Express
```

Open `http://localhost:8888/Default.aspx`. At this point, the application should work on the Windows machine. If it fails, first confirm that the original `/path` command still works; this isolates application problems from custom configuration problems.

## 9. Add access by computer hostname

The next objective is access from another machine at:

```text
http://VM-W11-Alberto:8888/Default.aspx
```

In the `Demo` site's `<bindings>` element, retain localhost and add the hostname:

```xml
<bindings>
  <binding protocol="http"
    bindingInformation="*:8888:localhost" />
  <binding protocol="http"
    bindingInformation="*:8888:VM-W11-Alberto" />
</bindings>
```

Save the file and stop IIS Express before restarting. IIS Express relies on Windows **HTTP.sys URL reservations**. A non-administrator may be allowed to register the localhost development URL but denied permission for a custom network hostname. In the demonstration, the console displayed:

```text
Failed to register URL "http://VM-W11-Alberto:8888/"
Error description: Access is denied. (0x80070005)
```

The fix was to grant the IIS Express user permission to register the exact URL prefix.

### Reserve the hostname URL

Open **Command Prompt as Administrator** and run:

```cmd
netsh http add urlacl url=http://VM-W11-Alberto:8888/ user="IH\albertoi"
```

`IH\albertoi` is the account displayed in the successful example. On another machine, substitute the actual Windows account, obtainable with `whoami`. Verify:

```cmd
netsh http show urlacl
```

Look for the exact hostname and port, the intended user, and `Listen: Yes`. If a reservation already exists, inspect its owner rather than blindly adding or deleting it. A URL reservation controls who may register a listener; **it does not itself open the firewall or make the hostname resolvable**.

### If localhost subsequently reports access denied

In the demonstration, after the hostname reservation was added, localhost temporarily failed with `0x80070005`. Treat it as a separate URL prefix. Inspect existing reservations and active listeners first:

```cmd
netsh http show urlacl
netsh http show servicestate
```

If no suitable localhost reservation exists and IIS Express still cannot register it, an administrator can add a matching reservation for the same account:

```cmd
netsh http add urlacl url=http://localhost:8888/ user="IH\albertoi"
```

Restart IIS Express. The desired output includes **two successful registrations**, one for `localhost` and one for `VM-W11-Alberto`.

## 10. Open Windows Firewall for the trusted LAN

Successful local hostname access does not prove remote connectivity. On `VM-W11-Alberto`, open **PowerShell as Administrator** and create a narrowly scoped inbound rule:

```powershell
New-NetFirewallRule `
  -DisplayName "IIS Express LAN 8888" `
  -Direction Inbound `
  -Protocol TCP `
  -LocalPort 8888 `
  -RemoteAddress LocalSubnet `
  -Profile Private `
  -Action Allow
```

Check the rule:

```powershell
Get-NetFirewallRule -DisplayName "IIS Express LAN 8888"
```

This example permits local-subnet connections only when the firewall's **Private** profile applies. If the VM is on a Public profile, the rule will not match. Do not disable Windows Firewall wholesale. For tighter control, replace `LocalSubnet` with one or more specific client IP addresses.

## 11. Verify DNS, TCP connectivity and VM networking

On the server, find the VM's IPv4 address:

```cmd
ipconfig
```

On a second Windows computer, test name resolution and port connectivity:

```powershell
Resolve-DnsName VM-W11-Alberto
Test-NetConnection VM-W11-Alberto -Port 8888
```

`TcpTestSucceeded : True` confirms that the TCP connection can be established. Then test HTTP:

```powershell
curl.exe -v http://VM-W11-Alberto:8888/Default.aspx
```

If hostname resolution fails but you know the VM IP, use curl's `--resolve` option to test the hostname binding without changing DNS:

```powershell
curl.exe --noproxy "*" --resolve VM-W11-Alberto:8888:192.168.1.100 http://VM-W11-Alberto:8888/Default.aspx
```

Replace `192.168.1.100` with the **actual** VM address. This sends the expected HTTP host header while connecting to the specified IP. Typing the bare IP into a browser is not an equivalent test if IIS Express only has a hostname-specific binding.

If Windows runs inside VirtualBox, the VM network mode matters:

| VirtualBox mode | Consequence |
|---|---|
| Bridged | VM commonly receives an address reachable from the LAN, subject to network policy |
| NAT | Incoming connections generally need port forwarding |
| Host-only | Usually accessible from the host and host-only peers, not the entire LAN |
| Internal Network | Limited to connected VMs on that virtual network |

Also ensure the client can resolve `VM-W11-Alberto` through DNS, local name-resolution facilities or an appropriate hosts-file entry. Hostname resolution and network reachability are separate requirements.

## 12. Troubleshooting reference

| Symptom | Likely cause | Practical check |
|---|---|---|
| `Element not found` / `80070490` | Incomplete or mismatched native module configuration | Restore the original IIS Express template; keep its module sections |
| `Access is denied (0x80070005)` for hostname | Missing HTTP.sys URL permission | `netsh http show urlacl`; reserve exact hostname prefix |
| `Access is denied` for localhost | Conflicting or insufficient localhost reservation | Inspect URL ACLs and service state; add correct reservation only if needed |
| Site name not found | `/site` does not match XML site name | Check `name="Demo"` and `/site:"Demo"` |
| `Default.aspx` not found | Wrong physical path or URL | Point `physicalPath` at the website directory |
| HTTP 500 | Application/runtime/configuration exception | Check detailed error locally, `Web.config`, assemblies and event logs |
| Works locally, fails remotely | Firewall, DNS or VM networking | Test DNS, TCP 8888, then HTTP separately |
| HTTP 400 from remote | Host header or binding mismatch | Request `VM-W11-Alberto`, not an unconfigured bare IP |
| Native DLL load failure | 32/64-bit mismatch or missing dependency | Test matching IIS Express architecture and installed dependencies |

For verbose startup diagnostics, use `/trace:error`. For application-level errors, inspect the HTTP response, Windows Event Viewer, relevant ASP.NET logs and any enabled IIS Express request logging. Never enable detailed error disclosure to untrusted remote clients.

## 13. Operational and security guidance

IIS Express can be reached from other computers when the bindings, URL reservations, firewall and networking are correct, as this demonstration confirmed. That does **not** make it an appropriate production web server. It is normally started by a logged-in user, lacks the full operational lifecycle of IIS/WAS, and is not the recommended host for public or business-critical workloads.

For a shared development lab:

- Restrict port 8888 to trusted IP addresses or a trusted subnet.
- Avoid router port forwarding and direct internet exposure.
- Do not transmit sensitive credentials over plain HTTP on an untrusted network.
- Use HTTPS and appropriate certificate management when authentication or sensitive data is involved.
- Keep Windows, .NET Framework, IIS Express and application dependencies updated.
- Back up `D:\applicationhost.config` and `D:\iisexpress.bat` once the configuration is proven.
- Stop the console with `Q` when testing ends.

For production, deploy to **full IIS** on an appropriately supported Windows installation. Configure application pools, authentication, TLS, monitoring, logging, backups and deployment procedures for the actual business requirements.

## 14. Optional: Laragon integration

Laragon is useful for PHP, MySQL, PostgreSQL, Redis and other development services, but its Apache/Nginx servers do not natively execute ASP.NET Framework Web Forms. You can keep IIS Express separate and use Laragon to launch a custom batch script or external process, depending on the Laragon version and its process-management configuration. Avoid making Laragon's web server compete for port 8888. This integration is a convenience for development, not a replacement for IIS Express or a supported production deployment architecture.

## 15. Final checklist

- [ ] IIS Express executable installed and working.
- [ ] `Default.aspx` loads with the simple `/path` startup command.
- [ ] Original complete `applicationhost.config` copied to `D:\`.
- [ ] Existing `Clr4IntegratedAppPool` reused.
- [ ] `Demo` site points to `D:\Container2025\Demo\Demo`.
- [ ] Both `localhost:8888` and `VM-W11-Alberto:8888` bindings are present.
- [ ] Exact HTTP.sys URL reservations permit the IIS Express user.
- [ ] Firewall permits trusted client connections on TCP 8888.
- [ ] VM networking permits inbound LAN traffic.
- [ ] Remote browser opens `http://VM-W11-Alberto:8888/Default.aspx`.
- [ ] Working configuration and startup script backed up.

## References

1. [Microsoft: IIS Express Overview](https://learn.microsoft.com/en-us/iis/extensions/introduction-to-iis-express/iis-express-overview)
2. [Microsoft: IIS Express 10.0 download](https://www.microsoft.com/en-us/download/details.aspx?id=48264)
3. [Microsoft: Installing IIS components](https://learn.microsoft.com/en-us/iis-administration/api/installing-features)
4. [Microsoft: ASP.NET Core hosting and deployment](https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/) (for distinguishing modern ASP.NET Core hosting from traditional ASP.NET Framework Web Forms)

*Illustration note: The Mermaid diagram is editable directly in Markdown.*
