import { bindings, defineConfig } from 'cf/config'
import * as entrypoint from './src/index.ts' with { type: 'cf-worker' }

export default defineConfig({
  worker: {
    name: 'my-workers-template',
    entrypoint,
    compatibilityDate: '2026-12-19',
    observability: {
      enabled: true,
    },
  },
})
