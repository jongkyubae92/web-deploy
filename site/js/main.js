// ===== 설정 (여기만 본인 정보로 바꾸세요) =====
const GITHUB_USERNAME = 'jongkyubae92';
const SCROLL_TOP_THRESHOLD = 300; // 맨 위로 버튼이 나타나는 위치(px)
const NAV_THRESHOLD = 60;         // 네비게이션 배경이 바뀌는 위치(px)
const REVEAL_THRESHOLD = 0.2;     // 요소가 20% 보이면 애니메이션
const FORMSPREE_ID = 'xaejpqrz'; // formspree.io에서 만든 폼 ID (https://formspree.io/f/여기부분)

// ===== 요소 선택 =====
const root = document.documentElement;
const header = document.querySelector('.header');
const themeToggle = document.querySelector('.theme-toggle');
const hamburger = document.querySelector('.hamburger');
const navMenu = document.querySelector('.nav__menu');
const anchorLinks = document.querySelectorAll('a[href^="#"]');
const scrollTopBtn = document.querySelector('.scroll-top');
const typingEl = document.querySelector('.hero__typing');
const filtersEl = document.querySelector('.filters');
const statusEl = document.querySelector('.projects-status');
const gridEl = document.querySelector('.projects-grid');
const form = document.querySelector('.form');
const fields = form.querySelectorAll('input, textarea');
const successEl = document.querySelector('.form__success');

// ===== 1. 다크 모드: 이벤트 → 상태(theme) → 렌더링 =====
const systemDark = window.matchMedia('(prefers-color-scheme: dark)');

// 저장소를 쓸 수 없는 환경에서도 사이트가 멈추지 않게 try/catch
const loadTheme = () => {
  try { return localStorage.getItem('theme'); } catch { return null; }
};
const saveTheme = (value) => {
  try { localStorage.setItem('theme', value); } catch { /* 저장 실패는 무시 */ }
};

let theme = loadTheme() || (systemDark.matches ? 'dark' : 'light');

const renderTheme = () => {
  root.setAttribute('data-theme', theme);
  themeToggle.textContent = theme === 'dark' ? '☀️' : '🌙';
};

themeToggle.addEventListener('click', () => {
  theme = theme === 'dark' ? 'light' : 'dark';
  saveTheme(theme);
  renderTheme();
});

// 직접 고른 적이 없으면 시스템 설정을 따라간다
systemDark.addEventListener('change', ({ matches }) => {
  if (loadTheme()) return;
  theme = matches ? 'dark' : 'light';
  renderTheme();
});

// ===== 2. 햄버거 메뉴 =====
const renderMenuButton = () => {
  const isOpen = navMenu.classList.contains('active');
  hamburger.textContent = isOpen ? '✕' : '☰';
  hamburger.setAttribute('aria-expanded', String(isOpen));
  hamburger.setAttribute('aria-label', isOpen ? '메뉴 닫기' : '메뉴 열기');
};

hamburger.addEventListener('click', () => {
  navMenu.classList.toggle('active');
  renderMenuButton();
});

// ===== 3. 부드러운 스크롤 =====
anchorLinks.forEach((link) => {
  link.addEventListener('click', (event) => {
    event.preventDefault();
    const target = document.querySelector(link.getAttribute('href'));
    target.scrollIntoView({ behavior: 'smooth' });
    navMenu.classList.remove('active');
    renderMenuButton();
  });
});

// ===== 4. 스크롤 위치에 따른 변화 =====
const handleScroll = () => {
  header.classList.toggle('scrolled', window.scrollY >= NAV_THRESHOLD);
  scrollTopBtn.classList.toggle('show', window.scrollY >= SCROLL_TOP_THRESHOLD);
};
window.addEventListener('scroll', handleScroll);
scrollTopBtn.addEventListener('click', () => window.scrollTo({ top: 0, behavior: 'smooth' }));

// ===== 5. 스크롤 애니메이션 =====
const observer = new IntersectionObserver((entries) => {
  entries.forEach(({ isIntersecting, target }) => {
    if (!isIntersecting) return;
    target.classList.add('visible');
    observer.unobserve(target); // 한 번만 실행
  });
}, { threshold: REVEAL_THRESHOLD });

document.querySelectorAll('.reveal').forEach((el) => observer.observe(el));

// ===== 6. 타이핑 효과 =====
const typeText = (index = 0) => {
  const { text } = typingEl.dataset;
  typingEl.textContent = text.slice(0, index);
  if (index < text.length) setTimeout(() => typeText(index + 1), 80);
};

// ===== 7. GitHub 프로젝트: 상태 → 렌더링 =====
const projectState = {
  status: 'loading', // 'loading' | 'success' | 'error'
  repos: [],
  filter: 'All',
};

// API에서 받은 글자가 HTML 코드로 실행되지 않게 바꿔 준다
const escapeHTML = (value) => String(value)
  .replaceAll('&', '&amp;')
  .replaceAll('<', '&lt;')
  .replaceAll('>', '&gt;')
  .replaceAll('"', '&quot;');

const createCard = ({ name, description, language, stargazers_count: stars, html_url: url }) => `
  <article class="card project">
    <h3>${escapeHTML(name)}</h3>
    <p>${escapeHTML(description || '설명이 없습니다.')}</p>
    <small>${escapeHTML(language || '기타')} · ★ ${stars}</small>
    <a href="${escapeHTML(url)}" target="_blank" rel="noopener">GitHub에서 보기 →</a>
  </article>`;

const renderProjects = () => {
  const { status, repos, filter } = projectState; // 구조분해 할당
  filtersEl.innerHTML = '';
  statusEl.innerHTML = '';
  gridEl.innerHTML = '';

  if (status === 'loading') {
    statusEl.innerHTML = '<div class="spinner"></div><p>로딩 중...</p>';
    return;
  }
  if (status === 'error') {
    statusEl.innerHTML = `
      <p>프로젝트를 불러올 수 없습니다</p>
      <button type="button" class="btn retry">다시 시도</button>`;
    return;
  }
  if (repos.length === 0) {
    statusEl.textContent = '표시할 프로젝트가 없습니다';
    return;
  }

  const languages = ['All', ...new Set(repos.map(({ language }) => language || '기타'))];
  filtersEl.innerHTML = languages
    .map((lang) => `<button type="button" class="filter-btn ${lang === filter ? 'active' : ''}" data-lang="${escapeHTML(lang)}">${escapeHTML(lang)}</button>`)
    .join('');

  const visibleRepos = repos.filter(({ language }) => filter === 'All' || (language || '기타') === filter);
  gridEl.innerHTML = visibleRepos.map(createCard).join('');
};

const fetchProjects = async () => {
  projectState.status = 'loading';
  renderProjects();

  try {
    const response = await fetch(`https://api.github.com/users/${GITHUB_USERNAME}/repos?sort=updated&per_page=100`);
    // fetch는 404·403이어도 에러를 던지지 않으므로 직접 확인
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    projectState.repos = await response.json();
    projectState.filter = 'All';
    projectState.status = 'success';
  } catch (error) {
    console.error(error);
    projectState.status = 'error';
  }
  renderProjects();
};

// 이벤트 위임: 버튼은 렌더링마다 새로 만들어지므로,
// 항상 그 자리에 있는 부모(filtersEl, statusEl)에 리스너를 한 번만 단다
filtersEl.addEventListener('click', (event) => {
  const button = event.target.closest('.filter-btn');
  if (!button) return;
  projectState.filter = button.dataset.lang;
  renderProjects();
});

statusEl.addEventListener('click', (event) => {
  if (event.target.closest('.retry')) fetchProjects();
});

// ===== 8. 폼 유효성 검사: 입력 → 상태 → 에러 표시 =====
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const LABELS = { name: '이름을', email: '이메일을', message: '메시지를' };

const validate = ({ name, value }) => {
  const trimmed = value.trim();
  if (!trimmed) return `${LABELS[name]} 입력해 주세요.`;
  if (name === 'email' && !EMAIL_PATTERN.test(trimmed)) return '올바른 이메일 형식이 아닙니다.';
  return '';
};

const renderError = (field, message) => {
  document.querySelector(`#${field.id}-error`).textContent = message;
  field.classList.toggle('invalid', message !== '');
  field.setAttribute('aria-invalid', String(message !== ''));
};

fields.forEach((field) => {
  field.addEventListener('input', () => {
    successEl.textContent = '';
    renderError(field, validate(field));
  });
});

const submitBtn = form.querySelector('button[type="submit"]');

// 전송 상태: 'idle' | 'sending' → 버튼과 안내 문구에 반영
const renderSending = (isSending) => {
  submitBtn.disabled = isSending;
  submitBtn.textContent = isSending ? '보내는 중...' : '보내기';
};

const sendForm = async () => {
  renderSending(true);
  successEl.textContent = '';
  try {
    const response = await fetch(`https://formspree.io/f/${FORMSPREE_ID}`, {
      method: 'POST',
      headers: { Accept: 'application/json' }, // JSON으로 응답받아 페이지 이동 없이 처리
      body: new FormData(form),
    });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    form.reset();
    successEl.textContent = '메시지가 전송되었습니다. 감사합니다!';
  } catch (error) {
    console.error(error);
    successEl.textContent = '전송에 실패했습니다. 잠시 후 다시 시도해 주세요.';
  } finally {
    renderSending(false);
  }
};

form.addEventListener('submit', (event) => {
  event.preventDefault();
  const results = [...fields].map((field) => ({ field, message: validate(field) }));
  results.forEach(({ field, message }) => renderError(field, message));

  const firstInvalid = results.find(({ message }) => message);
  if (firstInvalid) {
    successEl.textContent = '';
    firstInvalid.field.focus();
    return;
  }
  sendForm();
});

// ===== 시작 =====
renderTheme();
handleScroll();
typeText();
fetchProjects();
