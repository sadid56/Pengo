export interface DistroItem {
  id: 'debian' | 'kali' | 'fedora' | 'arch';
  name: string;
  shortName: string;
  version: string;
  pm: string;
  color: string;
  rgb: string;
  tintHex: string;
  tagline: string;
  desc: string;
  desktops: string[];
}

export const DISTROS: DistroItem[] = [
  {
    id: 'debian',
    name: 'Debian',
    shortName: 'Debian',
    version: 'Trixie 13',
    pm: 'apt',
    color: '#D70A53',
    rgb: '215, 10, 83',
    tintHex: '#f472b6',
    tagline: 'Pre-built Trixie 13 ARM64 desktop',
    desc: 'Rock-solid base with all 5 desktop environments, ideal for daily work and development.',
    desktops: ['Pengo Lite', 'XFCE4', 'LXQt', 'KDE Plasma', 'Phosh'],
  },
  {
    id: 'kali',
    name: 'Kali Linux',
    shortName: 'Kali',
    version: 'Rolling',
    pm: 'apt',
    color: '#E53935',
    rgb: '229, 57, 53',
    tintHex: '#f87171',
    tagline: 'Pre-built Rolling security desktop',
    desc: 'Security auditing and networking distribution ready for ARM64 mobile hardware.',
    desktops: ['Pengo Lite', 'XFCE4'],
  },
  {
    id: 'fedora',
    name: 'Fedora',
    shortName: 'Fedora',
    version: 'Fedora 45',
    pm: 'dnf5',
    color: '#51A2DA',
    rgb: '81, 162, 218',
    tintHex: '#7dd3fc',
    tagline: 'Pre-built Fedora 45 ARM64 desktop',
    desc: 'Cutting-edge upstream packages with modern dnf5 and crisp desktop integration.',
    desktops: ['Pengo Lite', 'XFCE4', 'LXQt'],
  },
  {
    id: 'arch',
    name: 'Arch Linux',
    shortName: 'Arch',
    version: 'ARM64',
    pm: 'pacman',
    color: '#1793D1',
    rgb: '23, 147, 209',
    tintHex: '#8ab4f8',
    tagline: 'Pre-built ARM64 desktop',
    desc: 'Minimal rolling release with lightning-fast pacman package installs.',
    desktops: ['Pengo Lite', 'XFCE4', 'LXQt'],
  },
];

const GITHUB_OWNER = 'sadid56';
const GITHUB_REPO = 'Pengo';
const REPO_URL = `https://github.com/${GITHUB_OWNER}/${GITHUB_REPO}`;
const SITE_URL = `https://${GITHUB_OWNER}.github.io/${GITHUB_REPO}/`;

export const SITE_LINKS = {
  siteUrl: SITE_URL,
  ogImage: `${SITE_URL}images/pengo-icon.png`,
  repo: REPO_URL,
  releases: `${REPO_URL}/releases`,
  issues: `${REPO_URL}/issues`,
  releasesApi: `https://api.github.com/repos/${GITHUB_OWNER}/${GITHUB_REPO}/releases`,
  authorName: 'Sadid Hasan',
  authorUrl: `https://github.com/${GITHUB_OWNER}`,
} as const;

export const NAV_LINKS = [
  { href: '#distros', label: 'Distros' },
  { href: '#desktops', label: 'Desktops' },
  { href: '#features', label: 'Features' },
] as const;

export const FOOTER_LINKS = [
  { href: SITE_LINKS.repo, label: 'GitHub' },
  { href: SITE_LINKS.releases, label: 'Releases' },
  { href: SITE_LINKS.issues, label: 'Issues' },
] as const;

export const LATEST_FALLBACK_APK = {
  tag: 'v1.0.0-beta.1',
  fileName: 'pengo-v1.0.0-beta.1-arm64.apk',
  url: `${SITE_LINKS.releases}/download/v1.0.0-beta.1/pengo-v1.0.0-beta.1-arm64.apk`,
} as const;

export interface HeroShot {
  id: string;
  image: string;
  title: string;
  caption: string;
  alt: string;
}

export const HERO_SHOTS: HeroShot[] = [
  {
    id: 'terminal',
    image: '/images/shot-terminal.jpg',
    title: 'Terminal & Fastfetch',
    caption: 'Arch Linux ARM · Xfce4 4.20 · 90 Hz',
    alt: 'Pengo running Arch Linux ARM XFCE4 with fastfetch in terminal on Android',
  },
  {
    id: 'desktop',
    image: '/images/shot-desktop.jpg',
    title: 'Desktop & Files',
    caption: 'Thunar · ~/Android shared folder · Settings',
    alt: 'Pengo XFCE4 desktop showing Thunar file manager, Appearance settings, and shared Android folder',
  },
];

export const ENV_CHECKS = [
  'ARM64 runtime',
  'Embedded X11',
  'Graphics · Turnip / llvmpipe',
];

export const PERF_PROFILES = ['Auto', 'Lite', 'Balanced', 'Performance'];
export const PREVIEW_USERS = ['@sadid', '@mobile', '@dev'];
