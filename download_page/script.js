const preview = document.querySelector(".phone-frame");
const themeToggle = document.querySelector("#theme-toggle");
const menuToggle = document.querySelector("#menu-toggle");
const navigation = document.querySelector("#main-nav");
const navLinks = [...document.querySelectorAll(".nav-link")];
const faqItems = [...document.querySelectorAll(".faq-list details")];

document.documentElement.classList.add("js-ready");

// Theme preference
function getSavedTheme() {
  try {
    return localStorage.getItem("music-vault-theme");
  } catch {
    return null;
  }
}

function setTheme(theme) {
  const isDark = theme === "dark";
  document.documentElement.dataset.theme = theme;
  preview.href = `./assets/music-vault-${theme}.svg`;
  const screen = preview.querySelector("img");
  screen.src = preview.href;
  screen.alt = isDark ? "Music Vault song list" : "Music Vault album grid";

  themeToggle.setAttribute(
    "aria-label",
    isDark ? "Switch to light mode" : "Switch to dark mode",
  );

  const themeColor = document.querySelector('meta[name="theme-color"]');
  themeColor.setAttribute("content", isDark ? "#141619" : "#f8f9fb");

  try {
    localStorage.setItem("music-vault-theme", theme);
  } catch {
    // The theme still works if browser storage is disabled.
  }
}

setTheme(getSavedTheme() === "dark" ? "dark" : "light");

themeToggle.addEventListener("click", () => {
  setTheme(document.documentElement.dataset.theme === "dark" ? "light" : "dark");
});

// Responsive navigation
function setMenu(open) {
  navigation.classList.toggle("open", open);
  menuToggle.setAttribute("aria-expanded", String(open));
  menuToggle.setAttribute("aria-label", open ? "Close menu" : "Open menu");
}

menuToggle.addEventListener("click", (event) => {
  const open = menuToggle.getAttribute("aria-expanded") !== "true";
  setMenu(open);

  // The menu follows the logo in document order. Focus its first link
  // when opened with the keyboard, so navigation is immediately reachable.
  if (open && event.detail === 0 && navLinks.length) {
    navLinks[0].focus();
  }
});

function setActiveLink(hash) {
  navLinks.forEach((link) => {
    const active = link.getAttribute("href") === hash;
    link.classList.toggle("active", active);

    if (active) {
      link.setAttribute("aria-current", "location");
    } else {
      link.removeAttribute("aria-current");
    }
  });
}

navLinks.forEach((link) => {
  link.addEventListener("click", () => {
    setActiveLink(link.getAttribute("href"));
    setMenu(false);
  });
});

document.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && menuToggle.getAttribute("aria-expanded") === "true") {
    setMenu(false);
    menuToggle.focus();
  }
});

document.addEventListener("click", (event) => {
  if (!navigation.contains(event.target) && !menuToggle.contains(event.target) && !themeToggle.contains(event.target)) {
    setMenu(false);
  }
});

const navigationSections = ["#features", "#how-it-works", "#faq"].map(
  (selector) => document.querySelector(selector),
);
let scrollFrame = null;

function updateActiveNavigation() {
  let active = "#home";

  for (const section of navigationSections) {
    if (section.getBoundingClientRect().top <= 130) {
      active = `#${section.id}`;
    }
  }

  const hasScrolled = window.scrollY > 0;
  const atBottom =
    window.scrollY + window.innerHeight >= document.documentElement.scrollHeight - 4;

  if (hasScrolled && atBottom) {
    active = "#faq";
  }

  if (!navLinks.some(
    (link) => link.getAttribute("href") === active && link.classList.contains("active"),
  )) {
    setActiveLink(active);
  }

  scrollFrame = null;
}

function scheduleNavigationUpdate() {
  if (scrollFrame === null) {
    scrollFrame = window.requestAnimationFrame(updateActiveNavigation);
  }
}

window.addEventListener("scroll", scheduleNavigationUpdate, { passive: true });
window.addEventListener("resize", () => {
  if (window.innerWidth > 820) {
    setMenu(false);
  }
  scheduleNavigationUpdate();
});

window.addEventListener("hashchange", scheduleNavigationUpdate);
updateActiveNavigation();

// Native details/summary preserves keyboard and assistive-technology support.
// This also enforces a single open FAQ on browsers without details grouping.
faqItems.forEach((item) => {
  item.addEventListener("toggle", () => {
    if (item.open) {
      faqItems.forEach((other) => {
        if (other !== item) {
          other.open = false;
        }
      });
    }
  });
});

// Reveal only below-the-fold content. Unsupported browsers and users
// who request reduced motion always see the content immediately.
function initScrollReveal() {
  if (!("IntersectionObserver" in window) || !("matchMedia" in window)) {
    return;
  }

  const motionPreference = window.matchMedia("(prefers-reduced-motion: reduce)");
  if (motionPreference.matches) {
    return;
  }

  const revealItems = [...document.querySelectorAll(".reveal")];
  const observer = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.classList.remove("reveal-pending");
          observer.unobserve(entry.target);
        }
      });
    },
    { threshold: 0.05 },
  );

  revealItems.forEach((item) => {
    if (item.getBoundingClientRect().top > window.innerHeight) {
      item.classList.add("reveal-pending");
      observer.observe(item);
    }
  });

  motionPreference.addEventListener?.("change", (event) => {
    if (event.matches) {
      observer.disconnect();
      revealItems.forEach((item) => item.classList.remove("reveal-pending"));
    }
  });
}

initScrollReveal();

