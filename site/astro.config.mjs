import { defineConfig } from 'astro/config';
import tailwindcss from '@tailwindcss/vite';

const isGitHubPages = process.env.GITHUB_ACTIONS === 'true';

export default defineConfig({
  site: 'https://sadid56.github.io',
  base: isGitHubPages ? '/Pengo' : '/',
  output: 'static',
  devToolbar: {
    enabled: false,
  },
  build: {
    assets: '_astro',
  },
  vite: {
    plugins: [tailwindcss()],
  },
});
