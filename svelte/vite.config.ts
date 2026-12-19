import { defineConfig } from 'vite'
import { sveltekit } from '@sveltejs/kit/vite'
import tailwindcss from '@tailwindcss/vite'
import adapterStatic from '@sveltejs/adapter-static'
import adapterNode from '@sveltejs/adapter-node'
import path from 'node:path'

const adapter = process.env.VITE_BUILD_SSR === 'true'
	? adapterNode({
			out: 'dist',
		})
	: adapterStatic({
			pages: 'dist',
			fallback: '404.html',
		});

export default defineConfig({
	plugins: [
		sveltekit({
			adapter,
		}),
		tailwindcss(),
	],
	resolve: {
		alias: {
			$lib: path.join(import.meta.dirname, './src/lib'),
		},
	}
})
