# schema-companion.nvim

**Forked from the original repository [someone-stole-my-name/yaml-companion.nvim](https://github.com/someone-stole-my-name/yaml-companion.nvim) and expanded for a bit more modularity.**

> [!IMPORTANT]
> This plugin has been rewritten to be more modular and extendable. All the setup and configuration of the repository has changed. You can use the `legacy` branch if you want to use the old version while migrating.

## Features

- Works and intended to work with multiple language servers. Adapter based system, where you can define different configurations per language server.
- Can match multiple schemas at the same time, where the user can narrow down between the candidates.
  - Kubernetes and Backstage match each document separately. For multi-document YAML, the plugin caches a `schemaSequence` with one slot per document. Unmatched documents get an empty schema. After reordering documents, run `match()` again. A manual selection applies to the whole file.
- Supports arbitrary matchers to detect schema based on content.
  - Kubernetes resources can be matched utilizing the repository [yannh/kubernetes-json-schema](https://github.com/yannh/kubernetes-json-schema). ![kubernetes](./media/kubernetes.png)
  - Kubernetes CRD definitions can be matched utilizing the repository [datreeio/CRDs-catalog](https://github.com/datreeio/crds-catalog). ![kubernetes-crd](./media/kubernetes-crd.png)

## Installation

Requires Neovim 0.13 or newer and `curl` on the `PATH`. The plugin has no plugin dependencies; matchers check whether a schema exists with the built-in `vim.net.request`.

### lazy.nvim

```lua
return {
  "cenk1cenk2/schema-companion.nvim",
  opts = {},
}
```

## Configuration

Plugin has to be configured once, and the language servers can be added by extending the LSP configuration.

**If you do not configure the language server with the `setup_client` function, the plugin will not work for the given language server.**

> [!IMPORTANT]
> THIS PLUGIN IS A LITTLE BIT MORE INVOLVED THAN AVERAGE PLUGIN, PLEASE FOLLOW THE INSTRUCTIONS CAREFULLY.

### Setup

The default plugin configuration for the setup function is as below.

```lua
require("schema-companion").setup({
  log_level = vim.log.levels.INFO,
})
```

### Language Server Configuration

You can automatically extend your configuration of the language server by wrapping it with `schema-companion.setup_client` function.

The plugin has an adapter based system, where you can define different configurations per language server.

#### LSP Overlay Method

> [!WARNING]
> Please make sure to use the `./after/lsp` directory to load your language server configurations, because in some cases like this [issue](https://github.com/cenk1cenk2/schema-companion.nvim/issues/24), something else might overwrite it and the plugin will not function correctly.

##### Yaml Language Server

```lua
-- your LSP file: ./after/lsp/yamlls.lua
return require("schema-companion").setup_client(
  require("schema-companion").adapters.yamlls.setup({
    sources = {
      -- your sources for the language server
      require("schema-companion").sources.matchers.kubernetes.setup({ version = "master" }),
      require("schema-companion").sources.lsp.setup(),
      require("schema-companion").sources.schemas.setup({
        {
          name = "Kubernetes master",
          uri = "https://raw.githubusercontent.com/yannh/kubernetes-json-schema/master/master-standalone-strict/all.json",
        },
      }),
    },
  }),
  {
    --- your yaml language server configuration
  }
)
```

##### Helm Language Server

Helm buffers diagnostics by default. Set `showDiagnosticsDirectly` to see changes immediately when switching schemas, even when the number of errors stays the same.

```lua
-- your LSP file: ./after/lsp/helm_ls.lua
return require("schema-companion").setup_client(
  require("schema-companion").adapters.helmls.setup({
    sources = {
      -- your sources for the language server
      require("schema-companion").sources.matchers.kubernetes.setup({ version = "master" }),
    },
  }),
  {
    settings = { ["helm-ls"] = { yamlls = { showDiagnosticsDirectly = true } } },
  }
)
```

##### Json Language Server

```lua
-- your LSP file: ./after/lsp/jsonls.lua
return require("schema-companion").setup_client(
  require("schema-companion").adapters.jsonls.setup({
    sources = {
      require("schema-companion").sources.lsp.setup(),
      require("schema-companion").sources.none.setup(),
    },
  }),
  {
    --- your language server configuration
  }
)
```

##### LemMinX (XML)

```lua
-- your LSP file: ./after/lsp/lemminx.lua
local companion = require("schema-companion")

return companion.setup_client(companion.adapters.lemminx.setup({
  sources = {
    companion.sources.lsp.setup(),
    companion.sources.schemas.setup({ { name = "Invoice", uri = "/path/to/invoice.xsd" } }),
    companion.sources.none.setup(),
  },
}))
```

LemMinX lists configured `xml.fileAssociations` entries. Selecting an XSD puts an exact file rule before configured globs. For validation, this can override `xsi:noNamespaceSchemaLocation`. The statusline shows the selection, not a server-confirmed grammar. Helm also reports selections and lists configured schemas from `helm-ls.yamlls.config.schemas`.

##### Taplo

```lua
-- your LSP file: ./after/lsp/taplo.lua
return require("schema-companion").setup_client(
  require("schema-companion").adapters.taplo.setup({
    sources = {
      require("schema-companion").sources.lsp.setup(),
      require("schema-companion").sources.none.setup(),
    },
  }),
  {
    --- your language server configuration
  }
)
```

##### Tombi

> [!NOTE]
> Requires Tombi v0.7.19+ for the `tombi/listSchemas`, `tombi/getStatus`, and `tombi/associateSchema` custom LSP commands.

```lua
-- your LSP file: ./after/lsp/tombi.lua
return require("schema-companion").setup_client(
  require("schema-companion").adapters.tombi.setup({
    sources = {
      require("schema-companion").sources.lsp.setup(),
      require("schema-companion").sources.none.setup(),
    },
  }),
  {
    --- your language server configuration
  }
)
```

#### LSP Config Method (deprecated)

You can also use the `lspconfig` method to setup the language server, where the same methodology applies.

```lua
require("lspconfig").yamlls.setup(require("schema-companion").setup_client(adapter, {
  -- your yaml language server configuration
}))
```

### Adapters

You can use specific adapters or bring your own adapter to implement schema support for a given language server.

Adapter is responsible for following.

- Hooking the LSP for schema companion to initiate it.
- Communicating with the LSP to get available or current schemas.
- Updating the configuration of LSP on schema changes.

**Every language server is supposed to have its own adapter to function properly.**

Available adapters for the plugin is as follows.

- `require("schema-companion").adapters.yamlls.setup()`
- `require("schema-companion").adapters.helmls.setup()`
- `require("schema-companion").adapters.jsonls.setup()`
- `require("schema-companion").adapters.lemminx.setup()`
- `require("schema-companion").adapters.taplo.setup()`
- `require("schema-companion").adapters.tombi.setup()`

**WITH THE CURRENT MODULAR ARCHITECTURE REALLY REALLY WILL APPRECIATE ANY CONTRIBITIONS.**

### Sources

Sources can be added into adapters which implies that for a given adapter they are provider of schemas. Therefore sources can be configured per language server.

Whenever you call the setup function of the adapter, you can pass the source provider to given language server configuration.

Available sources for the plugin is as follows.

#### LSP

To enable language server implicitly using schemas provided by the language server you have to load the given source.

```lua
sources = {
  -- your sources for the language server
  require("schema-companion").sources.lsp.setup()
},
```

#### Schemas

You can provide static set of schemas where you do want to only manual selection with it, you can use the schemas source.

```lua
sources = {
  -- your sources for the language server
  require("schema-companion").sources.schemas.setup({
    {
      name = "Kubernetes v1.29",
      uri = "https://raw.githubusercontent.com/yannh/kubernetes-json-schema/master/v1.29.7-standalone-strict/all.json",
    },
    {
      name = "Kubernetes v1.30",
      uri = "https://raw.githubusercontent.com/yannh/kubernetes-json-schema/master/v1.30.3-standalone-strict/all.json",
    },
  })
},
```

#### Matchers

Matchers are custom functionality that behaves and matches a schema depending on the content of the file.

Available matchers for the plugin is as follows.

##### Kubernetes

```lua
sources = {
  -- your sources for the language server
  require("schema-companion").sources.matchers.kubernetes.setup({
    version = "master"
  })
},
```

##### Helm values, Cloud-init and Backstage

```lua
local matchers = require("schema-companion").sources.matchers
local sources = {
  matchers.helm_values.setup(),
  matchers.cloud_init.setup(),
  matchers.backstage.setup({ version = "latest" }),
}
```

On `yamlls`, `helm_values` looks for a readable `values.schema.json` next to the nearest `Chart.yaml` for `values.yaml`. It stops at a subchart even if that chart has no schema. Cloud-init recognizes a first-line `#cloud-config`. Backstage uses `apiVersion` and `kind` from the same document.

#### None

None removes the plugin's association for this file. Server defaults, configured globs and inline declarations can still apply. Taplo and Tombi cannot remove an association through their current APIs. Select another schema or restart the client to clear it.

```lua
sources = {
  -- your sources for the language server
  require("schema-companion").sources.none.setup()
},
```

## Usage

### Select From All Available Schemas

You can select the schema of your desired choice from a list of schemas and apply it to the current buffer.

```lua
require("schema-companion").select_schema()
```

### Select From Matching Schemas

If there are multiple matches for the buffer, you can select the schema manually from the ones that matches.

```lua
require("schema-companion").select_matching_schema()
```

### Current Schema

```lua
local schema = require("schema-companion").get_current_schemas()
```

This can be further utilized in `lualine` as follows.

```lua
-- your lualine configuration
require("lualine").setup({
  sections = {
    lualine_c = {
      {
        function()
          return ("%s %s"):format(nvim.ui.icons.ui.Table, require("schema-companion").get_current_schemas() or "none"):sub(0, 128)
        end,
        cond = function()
          return package.loaded["schema-companion"] and require("schema-companion").get_current_schemas() ~= nil
        end,
      },
    },
  },
})
```

### Rematch for Buffer

In some cases you want to create your yaml file from scratch, instead of reloading the buffer you can also trigger match process again.

```lua
--- force the match to not use the current schema
require("schema-companion").match()
```
