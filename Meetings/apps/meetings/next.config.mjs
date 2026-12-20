import path from 'node:path';
const nextConfig = {
  reactStrictMode: true,
  poweredByHeader: false,
  output: 'standalone',
  outputFileTracingRoot: path.resolve(import.meta.dirname, '../..'),
  experimental: { externalDir: true, cpus: 2 },
  outputFileTracingIncludes: { '/board-assets/**/*': ['../../node_modules/@excalidraw/excalidraw/dist/prod/fonts/**/*.woff2'], '/pdf-worker': ['../../node_modules/pdfjs-dist/build/pdf.worker.mjs', '../../node_modules/pdfjs-dist/package.json', '../../node_modules/pdfjs-dist/LICENSE'] },
  async headers() {
    return [{source: '/:path*', headers: [
      {key: 'X-Content-Type-Options', value: 'nosniff'},
      {key: 'Referrer-Policy', value: 'no-referrer'},
      {key: 'X-Frame-Options', value: 'DENY'},
      {key: 'Permissions-Policy', value: 'camera=(self), microphone=(self), display-capture=(self), geolocation=()'},
    ]}, {source:'/study',headers:[
      {key:'X-Frame-Options',value:'SAMEORIGIN'},
      {key:'Content-Security-Policy',value:"frame-ancestors 'self'"},
      {key:'Permissions-Policy',value:'camera=(), microphone=(), display-capture=(), geolocation=()'},
      {key:'Cache-Control',value:'private, no-store'},
    ]}];
  },
};
export default nextConfig;
