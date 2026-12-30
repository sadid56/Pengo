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
