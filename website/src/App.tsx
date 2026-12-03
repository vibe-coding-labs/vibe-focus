import { useEffect, useRef, useState } from 'react';
import { MonitorFrame } from './components/MonitorFrame';

const RELEASES_URL = 'https://github.com/vibe-coding-labs/vibe-focus/releases';
const REPO_URL = 'https://github.com/vibe-coding-labs/vibe-focus';
const LICENSE_URL = `${REPO_URL}/blob/main/LICENSE`;
const LATEST_VERSION = '0.1.5';
// vite base=/vibe-focus/（GitHub Pages 项目页）：public 资源必须拼 BASE_URL，否则线上 404
const BASE = import.meta.env.BASE_URL;

/* ---------------------------------- 图标（手绘描边风） ---------------------------------- */

type IconProps = { className?: string };

const IconBolt = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
    <path d="M13 2 4.5 13.5H11L10 22l8.5-11.5H13L13 2z" />
  </svg>
);

const IconBubble = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
    <path d="M21 11.5a8.5 8.5 0 0 1-8.5 8.5c-1.5 0-2.9-.4-4.1-1L3 20l1.1-4.2A8.5 8.5 0 1 1 21 11.5z" />
    <path d="M8 10h8M8 13.5h5" />
  </svg>
);

const IconGrid = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
    <rect x="3" y="3" width="8" height="8" rx="1.5" />
    <rect x="13" y="3" width="8" height="8" rx="1.5" />
    <rect x="3" y="13" width="8" height="8" rx="1.5" />
    <rect x="13" y="13" width="8" height="8" rx="1.5" />
  </svg>
);

const IconSessions = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
    <path d="M3 12a9 9 0 1 0 9-9" />
    <path d="M12 7v5l3.5 3.5" />
    <path d="M3 3l4 2-2 4" />
  </svg>
);

const IconMap = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
    <rect x="2.5" y="5" width="14" height="11" rx="1.5" />
    <rect x="15" y="9" width="6.5" height="10" rx="1.5" />
    <circle cx="7" cy="9" r="1.2" />
    <path d="M5.5 13.5h6" />
  </svg>
);

const IconGlobe = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
    <circle cx="12" cy="12" r="9" />
    <path d="M3 12h18" />
    <path d="M12 3a14.5 14.5 0 0 1 0 18 14.5 14.5 0 0 1 0-18z" />
  </svg>
);

const IconShield = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
    <path d="M12 3l7 3v5c0 4.5-3 8.5-7 10-4-1.5-7-5.5-7-10V6l7-3z" />
    <path d="M9.5 11.5l2 2 3.5-4" />
  </svg>
);

const IconGithub = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="currentColor">
    <path d="M12 2C6.48 2 2 6.58 2 12.25c0 4.53 2.87 8.37 6.84 9.73.5.1.68-.22.68-.49 0-.24-.01-.88-.01-1.73-2.78.62-3.37-1.37-3.37-1.37-.45-1.18-1.11-1.5-1.11-1.5-.91-.63.07-.62.07-.62 1 .07 1.53 1.06 1.53 1.06.89 1.57 2.34 1.12 2.91.85.09-.66.35-1.11.63-1.37-2.22-.26-4.56-1.14-4.56-5.07 0-1.12.39-2.03 1.03-2.75-.1-.26-.45-1.3.1-2.7 0 0 .84-.28 2.75 1.05a9.36 9.36 0 0 1 5 0c1.91-1.33 2.75-1.05 2.75-1.05.55 1.4.2 2.44.1 2.7.64.72 1.03 1.63 1.03 2.75 0 3.94-2.34 4.8-4.57 5.06.36.32.68.94.68 1.9 0 1.37-.01 2.47-.01 2.81 0 .27.18.6.69.49A10.26 10.26 0 0 0 22 12.25C22 6.58 17.52 2 12 2z" />
  </svg>
);

const IconStar = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="currentColor">
    <path d="M12 2.6l2.9 5.9 6.5.95-4.7 4.6 1.1 6.45L12 17.45 6.2 20.5l1.1-6.45L2.6 9.45l6.5-.95L12 2.6z" />
  </svg>
);

const IconDownload = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
    <path d="M12 3v12" />
    <path d="M7 11l5 5 5-5" />
    <path d="M4 20h16" />
  </svg>
);

const IconTerminal = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
    <rect x="3" y="4" width="18" height="16" rx="2.5" />
    <path d="M7 9l3 3-3 3" />
    <path d="M12.5 15H17" />
  </svg>
);

const IconApple = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="currentColor">
    <path d="M16.7 12.9c0-2.4 2-3.6 2.1-3.7-1.1-1.7-2.9-1.9-3.5-1.9-1.5-.2-2.9.9-3.7.9-.8 0-1.9-.9-3.2-.86-1.6 0-3.1 1-4 2.4-1.7 3-.4 7.3 1.2 9.7.8 1.2 1.8 2.5 3.1 2.4 1.2-.05 1.7-.8 3.2-.8s1.9.8 3.2.77c1.3 0 2.2-1.2 3-2.4.9-1.4 1.3-2.7 1.3-2.8-.03-.01-2.6-1-2.7-3.9zM14.4 5.2c.7-.8 1.1-2 1-3.2-1 .04-2.2.66-2.9 1.5-.6.7-1.2 1.9-1 3 1.1.1 2.2-.55 2.9-1.3z" />
  </svg>
);

/* ---------------------------------- 数据 ---------------------------------- */

const pains = [
  {
    title: '副屏窗口反复扭头看',
    text: '带鱼屏、曲面屏、双屏用户在编码时频繁扭头看副屏终端，一天下来颈椎先罢工。'
  },
  {
    title: 'AI 响应要人盯着',
    text: 'Claude Code 跑长任务时，你不知道它什么时候完成，只能反复切过去看。'
  },
  {
    title: '录屏演示前手忙脚乱',
    text: '窗口跑在副屏，录屏、开会、直播前要手动拖回主屏、拉尺寸、摆半天。'
  },
  {
    title: '聚焦之后回不去',
    text: '临时聚焦完成后，原始位置和大小很难精确复原，桌面越摆越乱。'
  }
];

const smallCapabilities = [
  {
    icon: <IconBubble />,
    title: '⌃X 输入气泡',
    text: '不切窗口直接下指令：Markdown 实时渲染、↑↓ 翻历史、⌘Y 历史面板、AX 落地验证保证回车必达。'
  },
  {
    icon: <IconGrid />,
    title: '网格布局',
    text: '把散落的窗口一键捕获进网格，多屏逐格铺位；临时拼装的工作台随时可恢复。'
  },
  {
    icon: <IconSessions />,
    title: '会话恢复',
    text: '重启或重连后，多屏 × 多工作区的终端会话窗口布局完整还原，直接接着上次干。'
  },
  {
    icon: <IconMap />,
    title: '屏幕小地图 + 空间角标',
    text: 'Minimap 浮层实时显示每块屏的窗口分布，「屏号-位次」角标让窗口去向一目了然。'
  },
  {
    icon: <IconGlobe />,
    title: 'LAN 远程',
    text: 'SSH 到远程机器跑的 Claude Code 会话，一样触发本机的自动拉窗——远程编码同款体验。'
  },
  {
    icon: <IconShield />,
    title: '权限自愈与诊断',
    text: '辅助功能授权竞态自动检测自愈，Doctor 一键体检授权、Hook 连接与快捷键状态。'
  }
];

const terminals = ['Terminal.app', 'iTerm2', 'Warp', 'Ghostty', 'Alacritty', 'kitty', 'VS Code', 'Cursor'];

const hookSteps = [
  { key: 'start', title: '副屏开始对话', desc: '在副屏终端正常启动 Claude Code，专注写你的需求。' },
  { key: 'focus', title: 'Claude 完成响应', desc: 'Stop 事件触发，Vibe Focus 立即收到通知。' },
  { key: 'review', title: '窗口自动到主屏', desc: '终端被拉回主屏铺满，视线不用离开正前方。' },
  { key: 'stay', title: '继续输入，窗口不动', desc: '提交与语音输入期间窗口保持原地，绝不打断你的节奏。' }
];

const faqs = [
  {
    q: 'Vibe Focus 为什么能保护颈椎？',
    a: '带鱼屏、曲面屏等大屏用户经常需要扭头看副屏窗口。Vibe Focus 把「看副屏」变成「窗口自己来主屏」：一键快捷键，或 Claude Code 完成响应时自动拉回，显著减少扭头次数。'
  },
  {
    q: 'Claude Code / Codex 集成如何工作？',
    a: 'Vibe Focus 在本地启动一个 HTTP 服务器接收 Hook 事件：Claude 完成响应（Stop）时自动把绑定终端拉回主屏；你提交 Prompt 或语音输入期间，窗口保持原地不动。支持本地与 LAN 远程会话，通过 TTY、PPID、会话 ID 精确匹配窗口，多实例并行不串窗。'
  },
  {
    q: '输入气泡是什么？',
    a: '按 ⌃X 唤出的浮动输入框：不切窗口、不打断当前终端，直接输入要发给 Claude Code / Codex 的指令。支持 Markdown 实时渲染（Typora 式）、↑↓ 翻阅历史、⌘Y 打开历史面板回填草稿。回车提交前会通过 AX 落地验证确保粘贴完成后再发送，长文本也不会出现「进了输入框没发送」的情况。'
  },
  {
    q: '它和 macOS 原生全屏有什么区别？',
    a: '原生全屏会切到独立 Space，进出代价大；Vibe Focus 是把窗口铺满主屏可见区域，不改变你的桌面结构，适合短流程聚焦，结束后一键精确恢复。'
  },
  {
    q: '为什么需要辅助功能权限？',
    a: '移动和调整其他 App 的窗口是 macOS 的受保护能力，首次使用必须授予辅助功能权限。如果授权异常，设置页可一键诊断并复制重置命令；Vibe Focus 还内置授权竞态自愈，多数异常无需手动处理。'
  },
  {
    q: '支持哪些终端和 IDE？',
    a: 'Terminal.app、iTerm2、Warp、Ghostty、Alacritty、kitty 均已适配，IDE 集成终端支持 VS Code 与 Cursor。自动匹配逻辑按终端类型选择最佳策略。'
  },
  {
    q: '什么是跨工作区支持？',
    a: '安装 yabai 窗口管理器后，Vibe Focus 可以跨 Space 移动窗口：目标窗口在不可见工作区时先聚焦带切，再执行移动，配合两种恢复策略（切回原工作区 / 拉到当前工作区）。'
  },
  {
    q: '适合谁用？',
    a: '用 Claude Code / Codex 做 Vibe Coding 的开发者、多显示器深度办公用户、经常录屏演示的人收益最直接——尤其是 40 英寸以上带鱼屏、曲面屏用户。'
  }
];

/* ---------------------------------- 动效基建 ---------------------------------- */

/** 进视口显现：IntersectionObserver 常规触发 + rAF 扫描兜底（拖滚动条/End 键瞬跳会跳过交点，区块必须补显） */
function useRevealObserver() {
  useEffect(() => {
    const els = Array.from(document.querySelectorAll('.reveal'));
    if (!('IntersectionObserver' in window)) {
      els.forEach((el) => el.classList.add('is-visible'));
      return;
    }
    const pending = () =>
      els.filter((el) => !el.classList.contains('is-visible'));
    const sweep = () => {
      const vh = window.innerHeight;
      pending().forEach((el) => {
        if (el.getBoundingClientRect().top < vh * 1.02) {
          el.classList.add('is-visible');
        }
      });
    };
    const io = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add('is-visible');
            io.unobserve(entry.target);
          }
        });
      },
      { threshold: 0.05, rootMargin: '0px 0px -4% 0px' }
    );
    els.forEach((el) => io.observe(el));
    let ticking = false;
    const onScroll = () => {
      if (ticking) return;
      ticking = true;
      requestAnimationFrame(() => {
        sweep();
        ticking = false;
      });
    };
    window.addEventListener('scroll', onScroll, { passive: true });
    sweep();
    return () => {
      io.disconnect();
      window.removeEventListener('scroll', onScroll);
    };
  }, []);
}

/** 导航滚动毛玻璃 */
function useScrolled(threshold = 24) {
  const [scrolled, setScrolled] = useState(false);
  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > threshold);
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
    return () => window.removeEventListener('scroll', onScroll);
  }, [threshold]);
  return scrolled;
}

/** 视口内自动播放 */
function useInViewportPlay(ref: React.RefObject<HTMLVideoElement>) {
  const [playing, setPlaying] = useState(false);
  useEffect(() => {
    const video = ref.current;
    if (!video) return;
    const io = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            video.play().then(
              () => setPlaying(true),
              () => setPlaying(false)
            );
          } else {
            video.pause();
            setPlaying(false);
          }
        });
      },
      { threshold: 0.3 }
    );
    io.observe(video);
    return () => io.disconnect();
  }, [ref]);
  return playing;
}

/** GitHub star 数：运行时拉取真实值，失败则保持 null（诚实降级为 Star on GitHub） */
function useGitHubStars() {
  const [stars, setStars] = useState<number | null>(null);
  useEffect(() => {
    fetch('https://api.github.com/repos/vibe-coding-labs/vibe-focus')
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => {
        if (d && typeof d.stargazers_count === 'number') setStars(d.stargazers_count);
      })
      .catch(() => {});
  }, []);
  return stars;
}

/* ---------------------------------- 首屏窗口流动动画 ---------------------------------- */

/**
 * 三块实体屏（副屏 1 / 副屏 2 / 主屏）的桌面全景：
 * 副屏 1 里跑着 Claude 的终端窗口 → 响应完成/⌃Q → 窗口沿弧线飞到主屏铺满
 * → 停顿 → 精确飞回副屏原格。主屏只放一块大窗口，不铺窗口方阵。
 * 纯 CSS 循环动画，所有子元素共用同一 8s 时长保持同步。
 */
function WindowFlowAnim() {
  return (
    <div className="wf" role="img" aria-label="演示动画：副屏 1 的 Claude 终端在响应完成后自动移动到主屏铺满，随后精确回到副屏原位">
      <div className="wf-stage">
        <span className="wf-mon-label wf-label-s1">副屏 1</span>
        <span className="wf-mon-label wf-label-s2">副屏 2</span>
        <span className="wf-mon-label wf-label-main">主屏</span>

        {/* 副屏 1：日常多窗口工作区，Claude 终端在第 5 格 */}
        <div className="wf-mon wf-mon-s1">
          <div className="wf-screen">
            <span className="wf-menubar" aria-hidden="true">
              <i className="wf-apple" />
              <i className="wf-menu" /><i className="wf-menu" /><i className="wf-menu" />
              <span className="wf-status"><i /><i /><i /></span>
            </span>
            <i className="wf-tile wf-c-term wf-t1" />
            <i className="wf-tile wf-c-doc wf-t2" />
            <i className="wf-tile wf-c-code wf-t3" />
            <i className="wf-tile wf-c-code wf-t4" />
            <i className="wf-tile wf-slot wf-t5" />
            <i className="wf-tile wf-c-term wf-t6" />
            <span className="wf-mini">
              <span className="wf-mini-bar"><i /><i /><i /><em>claude</em></span>
              <span className="wf-mini-out" />
            </span>
            <span className="wf-pulse" aria-hidden="true" />
            <span className="wf-dock" aria-hidden="true"><i /><i /><i /><i /></span>
          </div>
        </div>

        {/* 副屏 2：另一块副屏，保持多窗口，不参与动画 */}
        <div className="wf-mon wf-mon-s2">
          <div className="wf-screen">
            <span className="wf-menubar" aria-hidden="true">
              <i className="wf-apple" />
              <i className="wf-menu" /><i className="wf-menu" /><i className="wf-menu" />
              <span className="wf-status"><i /><i /><i /></span>
            </span>
            <i className="wf-tile wf-c-doc wf-t1" />
            <i className="wf-tile wf-c-term wf-t2" />
            <i className="wf-tile wf-c-doc wf-t3" />
            <i className="wf-tile wf-c-code wf-t4" />
            <i className="wf-tile wf-c-doc wf-t5" />
            <i className="wf-tile wf-c-term wf-t6" />
            <span className="wf-dock" aria-hidden="true"><i /><i /><i /><i /></span>
          </div>
        </div>

        {/* 主屏：始终只有一块大窗口（编辑器），终端飞过来后铺满同一位置 */}
        <div className="wf-mon wf-mon-main">
          <div className="wf-screen">
            <span className="wf-menubar" aria-hidden="true">
              <i className="wf-apple" />
              <i className="wf-menu" /><i className="wf-menu" /><i className="wf-menu" />
              <span className="wf-status"><i /><i /><i /></span>
            </span>
            <span className="wf-main-win">
              <span className="wf-main-bar"><i /><i /><i /><em>main.swift — vibe-focus</em></span>
              <span className="wf-main-code" aria-hidden="true">
                <i>import AppKit</i>
                <i><b>final class</b> FocusController {'{'}</i>
                <i className="in1"><b>func</b> focus(_ win: Window) {'{'}</i>
                <i className="in2">move(win, to: .main)</i>
                <i className="in2">store(win.frame)</i>
                <i className="in1">{'}'}</i>
                <i className="in1"><b>func</b> restore() {'{ ... }'}</i>
                <i>{'}'}</i>
              </span>
            </span>
            <span className="wf-dock wf-dock-main" aria-hidden="true"><i /><i /><i /><i /><i /></span>
          </div>
          <span className="wf-stand" aria-hidden="true" />
        </div>

        {/* 飞行窗口：起始矩形 = 副屏 1 第 5 格，落位 = 主屏大窗口 */}
        <div className="wf-win">
          <span className="wf-win-bar">
            <i /><i /><i />
            <em>claude</em>
          </span>
          <span className="wf-win-prompt"><b>$</b>claude "重构这个模块"</span>
          <span className="wf-win-out">
            <i>✓ 分析完成 · 12 个文件</i>
            <i>→ 重构 WindowManager.swift</i>
            <i>→ 补全 FocusController.swift</i>
            <i>✓ 构建通过 · 0 errors</i>
            <i className="wf-win-last">&gt; 等待下一条指令</i>
          </span>
          <span className="wf-win-input"><i />⏎</span>
        </div>

        <div className="wf-key wf-key-focus">⌃Q</div>
        <div className="wf-key wf-key-restore">⌃Q</div>
        <svg className="wf-arrow" viewBox="0 0 100 100" aria-hidden="true">
          <path d="M84 6 C 38 22, 16 62, 32 92" vectorEffect="non-scaling-stroke" />
          <polygon points="32,99 22,82 43,84" />
        </svg>
      </div>
      <div className="wf-captions">
        <span className="wf-caption">
          <strong>Claude 完成响应</strong>窗口自己过来
        </span>
        <span className="wf-caption">
          <strong>再按 ⌃Q</strong>精确回到原位
        </span>
      </div>
    </div>
  );
}

/* ---------------------------------- 组件 ---------------------------------- */

function Nav() {
  const scrolled = useScrolled();
  const stars = useGitHubStars();
  const links = [
    ['#features', '功能'],
    ['#automation', '自动化'],
    ['#demo', '演示'],
    ['#download', '下载'],
    ['#faq', 'FAQ']
  ];
  return (
    <header className={`nav ${scrolled ? 'is-scrolled' : ''}`}>
      <div className="nav-inner">
        <a href="#top" className="nav-brand">
          <img src={`${BASE}logo.svg`} alt="Vibe Focus" className="nav-logo" />
          <span className="nav-brand-text">Vibe Focus</span>
        </a>
        <nav className="nav-links">
          {links.map(([href, label]) => (
            <a key={href} href={href}>{label}</a>
          ))}
        </nav>
        <a className="btn btn-primary btn-sm nav-cta" href="#download">
          <IconDownload className="btn-icon" />
          <span className="nav-cta-label">免费下载</span>
        </a>
        <a
          className="nav-github"
          href={REPO_URL}
          target="_blank"
          rel="noopener noreferrer"
          aria-label="GitHub 仓库"
        >
          <IconGithub />
          {stars !== null && (
            <span className="nav-github-stars">
              {stars >= 1000 ? `${(stars / 1000).toFixed(1)}k` : stars}
            </span>
          )}
        </a>
      </div>
    </header>
  );
}

function Hero() {
  const stars = useGitHubStars();
  return (
    <section className="hero" id="top">
      <div className="hero-blob hero-blob-a" aria-hidden="true" />
      <div className="hero-blob hero-blob-b" aria-hidden="true" />
      <div className="hero-inner">
        <div className="hero-copy">
          <span className="hero-badge reveal">
            <span className="hero-badge-dot" />
            macOS 菜单栏 · Claude Code / Codex 深度集成 · v{LATEST_VERSION}
          </span>
          <h1 className="hero-title reveal" style={{ '--delay': '0.04s' } as React.CSSProperties}>
            窗口自动就位，
            <br />
            编码<em className="grad-text">不再扭头</em>
          </h1>
          <p className="hero-sub reveal" style={{ '--delay': '0.08s' } as React.CSSProperties}>
            ⌃Q 一键把窗口拉到主屏，再按精确恢复；AI 对话结束窗口自己过来；
            ⌃X 输入气泡不切窗口直接下指令。拖窗、摆窗、盯屏，全部交给系统。
          </p>
          <div className="hero-actions reveal" style={{ '--delay': '0.12s' } as React.CSSProperties}>
            <a className="btn btn-primary btn-lg" href="#download">
              <IconDownload className="btn-icon" />
              免费下载 v{LATEST_VERSION}
            </a>
            <a className="btn btn-ghost btn-lg" href="#automation">
              看它如何工作
            </a>
            <a
              className="star-pill"
              href={REPO_URL}
              target="_blank"
              rel="noopener noreferrer"
            >
              <IconStar className="star-pill-icon" />
              {stars !== null ? stars : 'Star'}
              <span className="star-pill-label">on GitHub</span>
            </a>
          </div>
          <div className="hero-stats reveal" style={{ '--delay': '0.16s' } as React.CSSProperties}>
            <div className="hero-stat">
              <strong>⌃Q</strong>
              <span>一键聚焦 / 恢复</span>
            </div>
            <div className="hero-stat">
              <strong>⌃X</strong>
              <span>输入气泡直达</span>
            </div>
            <div className="hero-stat">
              <strong>2 大 CLI</strong>
              <span>Claude Code · Codex</span>
            </div>
            <div className="hero-stat">
              <strong>8+</strong>
              <span>终端与 IDE 适配</span>
            </div>
          </div>
        </div>
        <div className="hero-media reveal" style={{ '--delay': '0.1s' } as React.CSSProperties}>
          <div className="hero-media-glow" aria-hidden="true" />
          <WindowFlowAnim />
        </div>
      </div>
      <div className="terminal-strip" aria-hidden="true">
        <div className="terminal-strip-track">
          {[...terminals, ...terminals].map((t, i) => (
            <span key={i} className="terminal-chip">
              <IconTerminal className="terminal-chip-icon" />
              {t}
            </span>
          ))}
        </div>
      </div>
    </section>
  );
}

function Pains() {
  return (
    <section className="section" id="problem">
      <div className="section-head reveal">
        <span className="section-kicker">问题</span>
        <h2 className="section-title">多屏工作流里，这些动作每天都在浪费你</h2>
        <p className="section-lead">窗口管理与「盯着 AI」都是低频高打断的机械劳动，累积起来就是持续的颈椎与注意力损耗。</p>
      </div>
      <div className="pain-grid">
        {pains.map((p, i) => (
          <div className="pain-card reveal" key={p.title} style={{ '--delay': `${i * 0.04}s` } as React.CSSProperties}>
            <span className="pain-num">0{i + 1}</span>
            <h3>{p.title}</h3>
            <p>{p.text}</p>
          </div>
        ))}
      </div>
    </section>
  );
}

function Features() {
  return (
    <section className="section section-alt" id="features">
      <div className="section-head reveal">
        <span className="section-kicker">功能</span>
        <h2 className="section-title">从一个快捷键，长成一套窗口自动驾驶系统</h2>
        <p className="section-lead">0.1.x 持续迭代 30+ 个版本：聚焦、气泡、网格、会话恢复、小地图、远程联动，全部为你自动就位。</p>
      </div>
      <div className="feature-bento">
        <div className="feature-card feature-card-lg reveal">
          <div className="feature-lg-body">
            <div className="feature-icon"><IconBolt /></div>
            <h3>一键聚焦 / 恢复</h3>
            <p>
              ⌃Q 把当前窗口移到主屏并铺满可见区域，再按一次精确回到原位置、原尺寸——
              不切 Space，不动桌面结构。
            </p>
          </div>
          <div className="feature-lg-visual" aria-hidden="true">
            <span className="keycap">⌃Q</span>
            <span className="feature-lg-arrow">→</span>
            <span className="keycap keycap-ghost">⌃Q</span>
            <span className="feature-lg-note">移到主屏铺满 · 精确回到原位</span>
          </div>
        </div>
        <div className="feature-card feature-card-lg reveal" style={{ '--delay': '0.05s' } as React.CSSProperties}>
          <div className="feature-lg-body">
            <div className="feature-icon"><IconTerminal /></div>
            <h3>AI 对话自动聚焦</h3>
            <p>
              Claude Code / Codex 完成响应（Stop 事件）时，终端自动拉回主屏——
              响应好了窗口自己过来，不用盯。
            </p>
          </div>
          <div className="feature-lg-visual feature-lg-visual-flow" aria-hidden="true">
            <span className="flow-chip flow-chip-ai">Claude</span>
            <span className="flow-chip-arrow">→</span>
            <span className="flow-chip flow-chip-hook">Stop Hook</span>
            <span className="flow-chip-arrow">→</span>
            <span className="flow-chip flow-chip-main">主屏铺满</span>
          </div>
        </div>
        {smallCapabilities.map((c, i) => (
          <div className="feature-card feature-card-sm reveal" key={c.title} style={{ '--delay': `${(i % 3) * 0.04}s` } as React.CSSProperties}>
            <div className="feature-icon">{c.icon}</div>
            <h3>{c.title}</h3>
            <p>{c.text}</p>
          </div>
        ))}
      </div>
    </section>
  );
}

function Automation() {
  const [active, setActive] = useState(0);
  useEffect(() => {
    const t = setInterval(() => setActive((p) => (p + 1) % hookSteps.length), 2600);
    return () => clearInterval(t);
  }, []);

  return (
    <section className="section" id="automation">
      <div className="section-head reveal">
        <span className="section-kicker">自动化</span>
        <h2 className="section-title">Claude Code / Codex 完成响应，窗口自己过来</h2>
        <p className="section-lead">
          Hook 事件驱动，全程零手动：<strong>Stop</strong> 拉回主屏看结果，提交与语音输入期间窗口纹丝不动。
        </p>
      </div>

      <div className="flow reveal" data-step={active}>
        <div className="flow-stage" aria-hidden="true">
          <div className="flow-screens-top">
            <div className="flow-screen flow-screen-secondary">
              <span className="flow-screen-label">副屏 1</span>
              <span className="flow-disp">1</span>
              <span className="flow-tabs"><i className="is-on">工作区 1</i><i>工作区 2</i></span>
              <div className="flow-grid"><i className="flow-c-term" /><i className="flow-c-doc" /><i className="flow-c-code" /><i className="flow-c-code" />
                <i className="flow-cell-claude">
                  <div className="flow-window flow-window-code">
                    <span className="flow-window-dots"><i /><i /><i /></span>
                    <span className="flow-window-title">claude</span>
                    <div className="flow-window-lines"><i /><i className="short" /></div>
                  </div>
                </i>
                <i className="flow-c-doc" /></div>
            </div>
            <div className="flow-screen flow-screen-secondary">
              <span className="flow-screen-label">副屏 2</span>
              <span className="flow-disp">2</span>
              <span className="flow-tabs"><i>工作区 1</i><i className="is-on">工作区 2</i></span>
              <div className="flow-grid"><i className="flow-c-doc" /><i className="flow-c-term" /><i className="flow-c-doc" /><i className="flow-c-code" /><i className="flow-c-doc" /><i className="flow-c-term" /></div>
            </div>
          </div>
          <svg className="flow-arrow" viewBox="0 0 40 100" aria-hidden="true">
            <path d="M12 4 C 34 28, 34 62, 14 88" />
            <polygon className="flow-arrow-head" points="14,96 7,81 20,82" />
          </svg>
          <div className="flow-screen flow-screen-primary">
            <span className="flow-screen-label">主屏</span>
            <span className="flow-disp">主</span>
            <span className="flow-main-hint">专注主屏</span>
            <div className="flow-window flow-window-main">
              <span className="flow-window-dots"><i /><i /><i /></span>
              <span className="flow-window-title">claude — 响应完成</span>
              <div className="flow-window-lines"><i /><i /><i /><i className="short" /></div>
            </div>
            <div className="flow-bubble">
              <span className="flow-bubble-caret" />
              ⏎ 已自动提交 · 窗口不动
            </div>
          </div>
        </div>

        <div className="flow-steps">
          {hookSteps.map((s, i) => (
            <button
              key={s.key}
              type="button"
              className={`flow-step ${i === active ? 'is-active' : ''} ${i < active ? 'is-done' : ''}`}
              onClick={() => setActive(i)}
            >
              <span className="flow-step-index">{i + 1}</span>
              <span className="flow-step-body">
                <strong>{s.title}</strong>
                <span>{s.desc}</span>
              </span>
            </button>
          ))}
        </div>
        <p className="flow-hint reveal">
          <IconBolt className="flow-hint-icon" />
          点击任意步骤查看窗口行为 · 实际由 Hook 事件实时触发
        </p>
      </div>

      <div className="auto-cards">
        <div className="auto-card reveal">
          <h4>Stop → 拉回主屏</h4>
          <p>Claude 完成响应或会话结束时，绑定的终端窗口自动移动到主屏并铺满——多实例按会话精确绑定，不串窗。</p>
        </div>
        <div className="auto-card reveal" style={{ '--delay': '0.05s' } as React.CSSProperties}>
          <h4>输入期间绝不搬窗</h4>
          <p>你提交 Prompt、语音输入时窗口保持原地——自动化从不与你的手抢窗口，聚焦多久由你决定。</p>
        </div>
        <div className="auto-card reveal" style={{ '--delay': '0.1s' } as React.CSSProperties}>
          <h4>本地与远程同款</h4>
          <p>SSH 到局域网机器跑的 Claude Code / Codex 会话同样生效，转发器自动把 Hook 事件送回本机。</p>
        </div>
      </div>
    </section>
  );
}

function DemoVideo({ src }: { src: string }) {
  const videoRef = useRef<HTMLVideoElement>(null);
  const playing = useInViewportPlay(videoRef);
  return (
    <MonitorFrame isActive={playing} brand="Vibe Focus">
      <video
        ref={videoRef}
        className="demo-video"
        src={src}
        muted
        loop
        playsInline
        preload="metadata"
      />
    </MonitorFrame>
  );
}

function Demos() {
  return (
    <section className="section section-alt" id="demo">
      <div className="section-head reveal">
        <span className="section-kicker">演示</span>
        <h2 className="section-title">实际运行效果</h2>
        <p className="section-lead">聚焦、恢复与权限诊断的真实录屏，进入视口自动播放。</p>
      </div>
      <div className="demo-grid">
        <div className="demo-card reveal">
          <div className="demo-media">
            <MonitorFrame brand="Vibe Focus">
              <img src={`${BASE}demos/focus-to-main-display.gif`} alt="一键拉回主屏并铺满" loading="lazy" />
            </MonitorFrame>
          </div>
          <h3>一键拉回主屏并铺满</h3>
          <p>从副屏窗口到主屏聚焦态，一次按键完成。</p>
        </div>
        <div className="demo-card reveal" style={{ '--delay': '0.05s' } as React.CSSProperties}>
          <div className="demo-media">
            <DemoVideo src={`${BASE}demos/restore-original-layout.mp4`} />
          </div>
          <h3>再次触发，恢复原布局</h3>
          <p>窗口回到原位置与尺寸，桌面回到你摆好的样子。</p>
        </div>
        <div className="demo-card reveal" style={{ '--delay': '0.1s' } as React.CSSProperties}>
          <div className="demo-media">
            <DemoVideo src={`${BASE}demos/permissions-diagnostics.mp4`} />
          </div>
          <h3>权限与状态诊断</h3>
          <p>辅助功能授权、登录项、快捷键状态一站检查。</p>
        </div>
      </div>
    </section>
  );
}

function Download() {
  return (
    <section className="section" id="download">
      <div className="section-head reveal">
        <span className="section-kicker">下载</span>
        <h2 className="section-title">一分钟装好，马上少扭头</h2>
        <p className="section-lead">免费开源，从 GitHub Releases 下载最新构建，或用源码一行命令安装。</p>
      </div>
      <div className="download-card reveal">
        <div className="download-main">
          <div className="download-version">
            <span className="download-version-pill">
              <IconApple className="download-apple" />
              v{LATEST_VERSION} · Apple Silicon
            </span>
            <span className="download-version-note">菜单栏常驻 · 安装即用</span>
          </div>
          <div className="download-actions">
            <a className="btn btn-primary btn-lg" href={RELEASES_URL} target="_blank" rel="noopener noreferrer">
              <IconDownload className="btn-icon" />
              从 GitHub Releases 下载
            </a>
            <a className="btn btn-ghost" href={`${REPO_URL}#readme`} target="_blank" rel="noopener noreferrer">
              安装文档
            </a>
          </div>
        </div>
        <div className="download-steps">
          <div className="download-step">
            <span className="download-step-num">1</span>
            <div>
              <strong>下载解压</strong>
              <span>从 Releases 下载 <code>{`VibeFocus-${LATEST_VERSION}-macos.zip`}</code> 并解压。</span>
            </div>
          </div>
          <div className="download-step">
            <span className="download-step-num">2</span>
            <div>
              <strong>拖入「应用程序」</strong>
              <span>首次启动若被 Gatekeeper 拦截，右键 → 打开 一次即可。</span>
            </div>
          </div>
          <div className="download-step">
            <span className="download-step-num">3</span>
            <div>
              <strong>授予辅助功能权限</strong>
              <span>设置 → 隐私与安全性 → 辅助功能，勾选 VibeFocus；遇到异常用设置页 Doctor 一键诊断。</span>
            </div>
          </div>
        </div>
        <div className="download-source">
          <span>偏好源码安装？</span>
          <code>git clone {REPO_URL}.git &amp;&amp; cd vibe-focus &amp;&amp; ./install.sh</code>
        </div>
      </div>
    </section>
  );
}

function Faq() {
  return (
    <section className="section section-alt" id="faq">
      <div className="section-head reveal">
        <span className="section-kicker">FAQ</span>
        <h2 className="section-title">常见问题</h2>
      </div>
      <div className="faq-list reveal">
        {faqs.map((f) => (
          <details key={f.q} className="faq-item">
            <summary>
              {f.q}
              <span className="faq-chevron" aria-hidden="true" />
            </summary>
            <p>{f.a}</p>
          </details>
        ))}
      </div>
    </section>
  );
}

function Footer() {
  return (
    <footer className="footer">
      <div className="footer-inner">
        <div className="footer-brand">
          <img src={`${BASE}logo.svg`} alt="Vibe Focus" className="footer-logo" />
          <div>
            <strong>Vibe Focus</strong>
            <span>为多显示器 Vibe Coding 而生的窗口自动驾驶系统</span>
          </div>
        </div>
        <nav className="footer-links">
          <a href="#features">功能</a>
          <a href="#automation">自动化</a>
          <a href="#demo">演示</a>
          <a href="#download">下载</a>
          <a href={REPO_URL} target="_blank" rel="noopener noreferrer">GitHub</a>
          <a href={LICENSE_URL} target="_blank" rel="noopener noreferrer">License</a>
        </nav>
        <span className="footer-copy">© 2024-2026 Vibe Focus · Open Source under Apache-2.0</span>
      </div>
    </footer>
  );
}

export default function App() {
  useRevealObserver();
  return (
    <>
      <Nav />
      <main>
        <Hero />
        <Pains />
        <Features />
        <Automation />
        <Demos />
        <Download />
        <Faq />
      </main>
      <Footer />
    </>
  );
}
