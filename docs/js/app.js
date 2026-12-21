// ==========================================================================
// WORK TIME ADMIN DASHBOARD — CORE APPLICATION CONTROLLER
// ==========================================================================

document.addEventListener('DOMContentLoaded', () => {
  // 1. Initialize Theme
  const savedTheme = localStorage.getItem('wt_theme') || 'dark';
  window.appState.setTheme(savedTheme);

  // 2. Initialize Firebase
  window.firebaseService.init();

  // 3. Setup Navigation & Tabs
  setupTabNavigation();

  // 4. Setup Theme Toggle
  setupThemeToggle();

  // 5. Setup Filter Event Listeners
  setupDeviceFilters();
  setupFeedbackFilters();
  setupUserFilters();

  // 6. Setup Export & Actions
  setupExportActions();
  setupWhatsNewActions();
  setupUserModalActions();
  setupInAppAlertModalActions();

  // 7. Setup Auth & Demo Mode
  setupAuthHandlers();

  // 8. Subscribe to AppState changes
  window.appState.subscribe(renderDashboard);

  // 9. Initial Load: Check auth or load Demo Data
  checkInitialAuthAndLoad();
});

// ─── TAB NAVIGATION ──────────────────────────────────────────────────────────

function setupTabNavigation() {
  const tabButtons = document.querySelectorAll('.tab-btn');
  tabButtons.forEach((btn) => {
    btn.addEventListener('click', () => {
      const tabTarget = btn.getAttribute('data-tab');
      if (!tabTarget) return;

      tabButtons.forEach(b => b.classList.remove('active'));
      btn.classList.add('active');

      document.querySelectorAll('.tab-content').forEach(section => {
        section.classList.remove('active');
      });

      const targetSection = document.getElementById(`tab-${tabTarget}`);
      if (targetSection) targetSection.classList.add('active');

      window.appState.setTab(tabTarget);
    });
  });
}

// ─── THEME TOGGLE ────────────────────────────────────────────────────────────

function setupThemeToggle() {
  const toggleBtn = document.getElementById('theme-toggle-btn');
  if (toggleBtn) {
    toggleBtn.addEventListener('click', () => {
      window.appState.toggleTheme();
      // Re-render charts with new theme colors
      window.dashboardCharts.updateAll(window.appState.devices);
    });
  }
}

// ─── AUTH & INITIAL LOAD ─────────────────────────────────────────────────────

function setupAuthHandlers() {
  const modal = document.getElementById('auth-modal');
  const loginForm = document.getElementById('login-form');
  const demoBtn = document.getElementById('demo-mode-btn');
  const openLoginBtn = document.getElementById('open-login-btn');
  const logoutBtn = document.getElementById('logout-btn');

  if (openLoginBtn) {
    openLoginBtn.addEventListener('click', async () => {
      if (window.firebaseService.auth && window.firebaseService.auth.currentUser) {
        const email = window.firebaseService.auth.currentUser.email || 'Admin';
        if (confirm(`أنت مسجل الدخول حالياً بحساب:\n${email}\n\nهل ترغب في تسجيل الخروج والعودة للوضع التجريبي؟`)) {
          await window.firebaseService.signOut();
          window.appState.isAuthenticated = false;
          enableDemoMode();
          showToast('تم تسجيل الخروج — تم التحويل للوضع التجريبي');
        }
      } else {
        modal.classList.add('show');
      }
    });
  }

  const closeModalBtn = document.getElementById('close-modal-btn');
  if (closeModalBtn) {
    closeModalBtn.addEventListener('click', () => {
      modal.classList.remove('show');
    });
  }

  if (demoBtn) {
    demoBtn.addEventListener('click', () => {
      enableDemoMode();
      modal.classList.remove('show');
      showToast('تم تفعيل وضع العرض التجريبي (Demo Mode) بنجاح');
    });
  }

  if (loginForm) {
    loginForm.addEventListener('submit', async (e) => {
      e.preventDefault();
      const email = document.getElementById('login-email').value;
      const pass = document.getElementById('login-password').value;
      const submitBtn = loginForm.querySelector('button[type="submit"]');

      submitBtn.disabled = true;
      submitBtn.textContent = 'جارٍ التحقق...';

      try {
        await window.firebaseService.signIn(email, pass);
        modal.classList.remove('show');
        showToast('تم تسجيل الدخول بنجاح! جارٍ تحميل البيانات الحية');
        await loadLiveFirebaseData();
      } catch (err) {
        alert('فشل تسجيل الدخول: ' + (err.message || 'تأكد من البريد وكلمة المرور في Firebase'));
      } finally {
        submitBtn.disabled = false;
        submitBtn.textContent = 'تسجيل الدخول';
      }
    });
  }

  if (logoutBtn) {
    logoutBtn.addEventListener('click', async () => {
      await window.firebaseService.signOut();
      window.appState.isAuthenticated = false;
      enableDemoMode();
      showToast('تم تسجيل الخروج — تم التحويل للوضع التجريبي');
    });
  }

  // Refresh live data button
  const refreshBtn = document.getElementById('refresh-btn');
  if (refreshBtn) {
    refreshBtn.addEventListener('click', async () => {
      refreshBtn.classList.add('spinning');
      try {
        await loadLiveFirebaseData();
        showToast('تم تحديث البيانات الحية بنجاح 🔄');
      } catch (e) {
        showToast('تعذر التحديث المباشر — تحقق من الاتصال');
      } finally {
        setTimeout(() => refreshBtn.classList.remove('spinning'), 600);
      }
    });
  }
}

async function checkInitialAuthAndLoad() {
  try {
    // 1. Immediately attempt to fetch real data from Firebase
    await loadLiveFirebaseData();
  } catch (err) {
    console.warn("Could not load real data initially, falling back to demo mode:", err);
    enableDemoMode();
  }

  // 2. Setup auth listener if Firebase Auth is active
  if (window.firebaseService.auth) {
    window.firebaseService.auth.onAuthStateChanged(async (user) => {
      if (user) {
        window.appState.isAuthenticated = true;
        const loginBtn = document.getElementById('open-login-btn');
        if (loginBtn) {
          loginBtn.textContent = '👤 ' + (user.email ? user.email.split('@')[0] : 'Admin');
          loginBtn.title = 'اضغط لتسجيل الخروج';
        }
        // Auto-load live data when user is authenticated
        if (window.appState.isDemoMode) {
          try {
            await loadLiveFirebaseData();
          } catch (e) {
            console.warn("Auto-load live data failed after auth restore:", e);
          }
        }
      } else {
        window.appState.isAuthenticated = false;
        const loginBtn = document.getElementById('open-login-btn');
        if (loginBtn) {
          loginBtn.textContent = '🔐 تسجيل الدخول';
          loginBtn.title = 'تسجيل الدخول كمسؤول';
        }
      }
    });
  }
}

function enableDemoMode() {
  window.appState.setDemoMode(true);
  window.appState.setDevices(window.mockData.devices);
  window.appState.setFeedbacks(window.mockData.feedbacks);
  window.appState.setUsers(window.mockData.users);
  window.appState.setWhatsNew(window.mockData.whats_new);
}

async function loadLiveFirebaseData() {
  const modePill = document.getElementById('mode-indicator');
  if (modePill) {
    modePill.innerHTML = '<span class="badge-dot" style="background:#3b82f6"></span> جارٍ جلب البيانات الحية...';
    modePill.className = 'live-indicator';
  }

  try {
    const [devices, feedbacks, users, whatsNew] = await Promise.all([
      window.firebaseService.fetchDevices(),
      window.firebaseService.fetchFeedbacks(),
      window.firebaseService.fetchUsers(),
      window.firebaseService.fetchWhatsNew()
    ]);

    const devCount = Object.keys(devices || {}).length;

    window.appState.setDemoMode(false);
    window.appState.setDevices(devices);
    window.appState.setFeedbacks(feedbacks);
    window.appState.setUsers(users);
    window.appState.setWhatsNew(whatsNew);

    updateSyncTimestamp();
    showToast(`تم تحميل البيانات الحية بنجاح (${devCount} جهاز) 🟢`);

    // Setup real-time live listeners
    if (window.firebaseService.database) {
      window.firebaseService.listenDevices((liveDevs) => {
        window.appState.setDevices(liveDevs);
        updateSyncTimestamp();
      });
      window.firebaseService.listenFeedbacks((liveFbs) => {
        window.appState.setFeedbacks(liveFbs);
      });
      window.firebaseService.listenWhatsNew((liveWn) => {
        window.appState.setWhatsNew(liveWn);
      });
    }
  } catch (err) {
    console.warn("Could not fetch live Firebase data, switching to demo mode:", err);
    enableDemoMode();
    showToast('تعذر جلب البيانات الحية — تم التحويل للوضع التجريبي');
    throw err;
  }
}

// ─── FILTER EVENT LISTENERS ──────────────────────────────────────────────────

function setupDeviceFilters() {
  const searchInput = document.getElementById('dev-search');
  const engSelect = document.getElementById('dev-engagement-filter');
  const subSelect = document.getElementById('dev-sub-filter');
  const activitySelect = document.getElementById('dev-activity-filter');
  const osSelect = document.getElementById('dev-os-filter');
  const scaleSelect = document.getElementById('dev-scale-filter');
  const sortSelect = document.getElementById('dev-sort-filter');
  const resetBtn = document.getElementById('dev-reset-btn');

  let debounceTimer;
  if (searchInput) {
    searchInput.addEventListener('input', (e) => {
      clearTimeout(debounceTimer);
      debounceTimer = setTimeout(() => {
        window.appState.updateDeviceFilter('search', e.target.value);
      }, 200);
    });
  }

  if (engSelect) {
    engSelect.addEventListener('change', (e) => {
      window.appState.updateDeviceFilter('engagement', e.target.value);
    });
  }

  if (subSelect) {
    subSelect.addEventListener('change', (e) => {
      window.appState.updateDeviceFilter('subscription', e.target.value);
    });
  }

  if (activitySelect) {
    activitySelect.addEventListener('change', (e) => {
      window.appState.updateDeviceFilter('activity', e.target.value);
    });
  }

  if (osSelect) {
    osSelect.addEventListener('change', (e) => {
      window.appState.updateDeviceFilter('osVersion', e.target.value);
    });
  }

  if (scaleSelect) {
    scaleSelect.addEventListener('change', (e) => {
      window.appState.updateDeviceFilter('workScale', e.target.value);
    });
  }

  if (sortSelect) {
    sortSelect.addEventListener('change', (e) => {
      const [field, order] = e.target.value.split('-');
      window.appState.updateDeviceFilter('sortField', field);
      window.appState.updateDeviceFilter('sortOrder', order || 'desc');
    });
  }

  if (resetBtn) {
    resetBtn.addEventListener('click', () => {
      if (searchInput) searchInput.value = '';
      if (engSelect) engSelect.value = 'all';
      if (subSelect) subSelect.value = 'all';
      if (activitySelect) activitySelect.value = 'all';
      if (osSelect) osSelect.value = 'all';
      if (scaleSelect) scaleSelect.value = 'all';
      if (sortSelect) sortSelect.value = 'lastSeen-desc';
      window.appState.resetDeviceFilters();
    });
  }

  // Quick Chips
  document.querySelectorAll('.device-chip').forEach(chip => {
    chip.addEventListener('click', () => {
      document.querySelectorAll('.device-chip').forEach(c => c.classList.remove('active'));
      document.querySelectorAll('.eng-chip').forEach(c => c.classList.remove('active'));
      chip.classList.add('active');
      const val = chip.getAttribute('data-filter');
      window.appState.updateDeviceFilter('subscription', val);
      if (subSelect) subSelect.value = val;
    });
  });

  document.querySelectorAll('.eng-chip').forEach(chip => {
    chip.addEventListener('click', () => {
      document.querySelectorAll('.device-chip').forEach(c => c.classList.remove('active'));
      document.querySelectorAll('.eng-chip').forEach(c => c.classList.remove('active'));
      chip.classList.add('active');
      const val = chip.getAttribute('data-filter');
      window.appState.updateDeviceFilter('engagement', val);
      if (engSelect) engSelect.value = val;
    });
  });
}

function setupFeedbackFilters() {
  const searchInput = document.getElementById('fb-search');
  const typeSelect = document.getElementById('fb-type-filter');
  const contactSelect = document.getElementById('fb-contact-filter');
  const timeSelect = document.getElementById('fb-time-filter');
  const resetBtn = document.getElementById('fb-reset-btn');

  let debounceTimer;
  if (searchInput) {
    searchInput.addEventListener('input', (e) => {
      clearTimeout(debounceTimer);
      debounceTimer = setTimeout(() => {
        window.appState.updateFeedbackFilter('search', e.target.value);
      }, 200);
    });
  }

  if (typeSelect) {
    typeSelect.addEventListener('change', (e) => {
      window.appState.updateFeedbackFilter('type', e.target.value);
    });
  }

  if (contactSelect) {
    contactSelect.addEventListener('change', (e) => {
      window.appState.updateFeedbackFilter('hasContact', e.target.value);
    });
  }

  if (timeSelect) {
    timeSelect.addEventListener('change', (e) => {
      window.appState.updateFeedbackFilter('timeframe', e.target.value);
    });
  }

  if (resetBtn) {
    resetBtn.addEventListener('click', () => {
      if (searchInput) searchInput.value = '';
      if (typeSelect) typeSelect.value = 'all';
      if (contactSelect) contactSelect.value = 'all';
      if (timeSelect) timeSelect.value = 'all';
      window.appState.resetFeedbackFilters();
    });
  }
}

function setupUserFilters() {
  const searchInput = document.getElementById('usr-search');
  if (searchInput) {
    searchInput.addEventListener('input', (e) => {
      window.appState.userFilters.search = e.target.value;
      renderUsersTab();
    });
  }
}

// ─── RENDERING MAIN UI ───────────────────────────────────────────────────────

function renderDashboard(state) {
  // Update status badge (Live vs Demo)
  const modePill = document.getElementById('mode-indicator');
  if (modePill) {
    if (state.isDemoMode) {
      modePill.innerHTML = '<span class="badge-dot" style="background:#f59e0b"></span> وضع تجريبي (Demo)';
      modePill.className = 'live-indicator badge-warning';
    } else {
      modePill.innerHTML = '<span class="pulse-dot"></span> متصل بقاعدة Firebase';
      modePill.className = 'live-indicator badge-success';
    }
  }

  // Update Badge Counts
  const devBadge = document.getElementById('tab-count-devices');
  if (devBadge) devBadge.textContent = state.devices.length;

  const fbBadge = document.getElementById('tab-count-feedbacks');
  if (fbBadge) fbBadge.textContent = state.feedbacks.length;

  const usrBadge = document.getElementById('tab-count-users');
  if (usrBadge) usrBadge.textContent = state.users.length;

  const wnBadge = document.getElementById('tab-count-whatsnew');
  if (wnBadge) wnBadge.textContent = state.whatsNew.length;

  // Render KPIs
  renderOverviewKPIs(state);

  // Render Charts
  window.dashboardCharts.updateAll(state.devices);

  // Render Specific Tabs
  renderDevicesTab();
  renderFeedbacksTab();
  renderUsersTab();
  renderWhatsNewCards(state);
}

function renderOverviewKPIs(state) {
  const now = new Date();
  let activeToday = 0;
  let activeWeek = 0;
  let subscribedCount = 0;
  let totalWorkers = 0;
  let totalProjects = 0;
  let realEmployersCount = 0;

  state.devices.forEach((d) => {
    if (d.isSubscribed) subscribedCount++;
    totalWorkers += Number(d.employeeCount || 0);
    totalProjects += Number(d.projectsCount || 0);

    const eng = window.FilterEngine.getEngagementStatus(d);
    if (eng.isRealEmployer) realEmployersCount++;

    if (d.lastSeen) {
      const diffHours = (now - new Date(d.lastSeen)) / (1000 * 60 * 60);
      if (diffHours <= 24) activeToday++;
      if (diffHours <= 24 * 7) activeWeek++;
    }
  });

  const total = state.devices.length || 1;
  const subRate = Math.round((subscribedCount / total) * 100);

  setKpiText('kpi-total-devices', state.devices.length);
  setKpiText('kpi-real-employers', realEmployersCount);
  setKpiText('kpi-active-today', activeToday);
  setKpiText('kpi-active-week', activeWeek);
  setKpiText('kpi-sub-rate', `${subRate}%`);
  setKpiText('kpi-total-workers', totalWorkers);
  setKpiText('kpi-total-projects', totalProjects);
}

function setKpiText(id, val) {
  const el = document.getElementById(id);
  if (el) el.textContent = val;
}

// ─── RENDER DEVICES TAB ──────────────────────────────────────────────────────

function renderDevicesTab() {
  const tbody = document.getElementById('devices-tbody');
  const countEl = document.getElementById('filtered-devices-count');
  if (!tbody) return;

  const filtered = window.FilterEngine.filterDevices(
    window.appState.devices,
    window.appState.deviceFilters
  );

  if (countEl) countEl.textContent = `${filtered.length} من إجمالي ${window.appState.devices.length}`;

  if (filtered.length === 0) {
    tbody.innerHTML = `
      <tr>
        <td colspan="11" style="text-align: center; padding: 2.5rem; color: var(--text-muted);">
          🔍 لا توجد أجهزة تطابق معايير الفلترة المحددة
        </td>
      </tr>`;
    return;
  }

  tbody.innerHTML = filtered.map((dev) => {
    let subBadge = '';
    if (dev.isSubscribed) {
      const subDateStr = dev.subscriptionDate ? dev.subscriptionDate.split('T')[0] : '';
      const expDateStr = dev.subscriptionExpiryDate ? dev.subscriptionExpiryDate.split('T')[0] : '';
      subBadge = `
        <span class="badge badge-success"><span class="badge-dot"></span> مشترك مدفوع</span>
        ${subDateStr ? `<div style="font-size:0.72rem; color:var(--text-muted); margin-top:3px;">📅 بدء: <strong>${subDateStr}</strong></div>` : ''}
        ${expDateStr ? `<div style="font-size:0.72rem; color:var(--text-muted);">⏳ انتهاء: ${expDateStr}</div>` : ''}
      `;
    } else if (dev.isTrial) {
      let trialDaysHtml = '';
      if (dev.remainingTrialDays !== undefined && dev.remainingTrialDays !== null) {
        const days = Number(dev.remainingTrialDays);
        const daysColor = days <= 3 ? 'var(--color-danger)' : 'var(--color-warning)';
        const daysText = days <= 0 ? 'انتهت اليوم' : `متبقي <strong>${days}</strong> يوم`;
        trialDaysHtml = `<div style="font-size:0.72rem; color:${daysColor}; margin-top:3px;">⏳ ${daysText}</div>`;
      } else if (dev.firstSeen) {
        const diffDays = Math.floor((Date.now() - new Date(dev.firstSeen)) / (1000 * 60 * 60 * 24));
        const approxDays = Math.max(0, 14 - diffDays);
        trialDaysHtml = `<div style="font-size:0.72rem; color:var(--text-muted); margin-top:3px;">⏳ متبقي ~${approxDays} يوم (تقديري)</div>`;
      }
      subBadge = `<span class="badge badge-warning"><span class="badge-dot"></span> فترة تجريبية</span>${trialDaysHtml}`;
    } else {
      subBadge = '<span class="badge badge-neutral"><span class="badge-dot"></span> منتهي التجربة</span>';
    }

    const eng = window.FilterEngine.getEngagementStatus(dev);
    const shortUuid = dev.uuid ? `${dev.uuid.substring(0, 8)}...` : 'N/A';
    const lastSeenRelative = formatRelativeTime(dev.lastSeen);
    const countryHtml = formatCountryBadge(dev.countryCode, dev.currency);
    const hasFcmToken = Boolean(dev.fcmToken && String(dev.fcmToken).trim());
    const safeModel = (dev.deviceModel || '').replace(/'/g, "\\'");
    const backupHtml = formatBackupCell(dev);

    return `
      <tr>
        <td>
          <button class="btn btn-secondary btn-sm" onclick="copyToClipboard('${dev.uuid}')" title="نسخ المعرف الكامل">
            <code>${shortUuid}</code> 📋
          </button>
          <div style="margin-top:3px;">
            ${hasFcmToken
              ? `<span class="badge badge-success" style="font-size:0.65rem; padding:1px 6px;" title="جاهز لاستقبال إشعارات Push">🔔 Push جاهز</span>
                 <button class="btn btn-secondary btn-sm" style="font-size:0.65rem; padding:1px 6px; margin-right:3px;" onclick="copyToClipboard('${escapeHtml(dev.fcmToken)}')" title="نسخ FCM Token">📋 توكن</button>`
              : `<span class="badge badge-neutral" style="font-size:0.65rem; padding:1px 6px;" title="رسالة داخل التطبيق فقط">💬 داخل التطبيق</span>`}
          </div>
        </td>
        <td>
          <strong>${escapeHtml(dev.deviceModel || 'Unknown')}</strong>
          ${dev.appVersion ? `<div style="margin-top:2px;"><span class="badge badge-purple" style="font-size:0.7rem; padding:1px 6px;">v${escapeHtml(dev.appVersion)}</span></div>` : ''}
        </td>
        <td>${countryHtml}</td>
        <td>
          <span class="badge ${eng.badgeClass}">${eng.label}</span>
          <div style="font-size:0.7rem; color:var(--text-muted); margin-top:2px;">${eng.subLabel}</div>
        </td>
        <td>
          <span class="badge badge-purple">${escapeHtml(dev.osVersion || 'Android')}</span>
          ${dev.appLanguage ? `<div style="margin-top:2px;"><span class="badge" style="font-size:0.65rem; background:rgba(255,255,255,0.06);">${escapeHtml(dev.appLanguage.toUpperCase())}</span></div>` : ''}
        </td>
        <td>${subBadge}</td>
        <td>${backupHtml}</td>
        <td>
          <strong style="color:${dev.employeeCount > 0 ? 'var(--color-success)' : 'var(--text-muted)'};">${dev.employeeCount || 0}</strong> عامل
          ${dev.attendanceCount ? `<div style="font-size:0.7rem; color:var(--text-muted); margin-top:2px;">${dev.attendanceCount} يومية</div>` : ''}
        </td>
        <td>
          <strong style="color:${dev.projectsCount > 0 ? 'var(--color-purple)' : 'var(--text-muted)'};">${dev.projectsCount || 0}</strong> مشروع
        </td>
        <td>
          <span title="${dev.lastSeen || ''}">${lastSeenRelative}</span>
        </td>
        <td>
          <div style="display:flex; gap:6px; flex-wrap:wrap;">
            <button class="btn btn-primary btn-sm" onclick="window.openInAppAlertModal('${dev.uuid}', '${safeModel}', '', '')" title="إرسال إشعار ورسالة للمستخدم">
              🔔 تنبيه
            </button>
            <button class="btn btn-secondary btn-sm" onclick="handleDeleteDevice('${dev.uuid}')" style="color:var(--color-danger); border-color:rgba(239,68,68,0.25);" title="حذف الجهاز من قاعدة البيانات">
              🗑️ حذف
            </button>
          </div>
        </td>
      </tr>
    `;
  }).join('');
}

// ─── RENDER FEEDBACKS TAB ────────────────────────────────────────────────────

function renderFeedbacksTab() {
  const container = document.getElementById('feedbacks-grid');
  const countEl = document.getElementById('filtered-feedbacks-count');
  if (!container) return;

  const filtered = window.FilterEngine.filterFeedbacks(
    window.appState.feedbacks,
    window.appState.feedbackFilters
  );

  if (countEl) countEl.textContent = `${filtered.length} رسالة`;

  if (filtered.length === 0) {
    container.innerHTML = `
      <div style="grid-column: 1/-1; text-align: center; padding: 3rem; color: var(--text-muted); background: var(--bg-card); border-radius: var(--radius-lg); border: 1px solid var(--border-color);">
        📭 لا توجد رسائل أو مقترحات تطابق الفلتر الحالي
      </div>`;
    return;
  }

  container.innerHTML = filtered.map((fb) => {
    let typeClass = 'badge-neutral';
    if ((fb.type || '').includes('اقتراح')) typeClass = 'badge-warning';
    if ((fb.type || '').includes('مشكلة') || (fb.type || '').includes('عطل')) typeClass = 'badge-danger';
    if ((fb.type || '').includes('عام')) typeClass = 'badge-purple';

    const contact = (fb.contactInfo || '').trim();
    const isPhone = /^[0-9+\s-]{8,15}$/.test(contact);

    let contactAction = '';
    if (contact) {
      if (isPhone) {
        const cleanPhone = contact.replace(/[^0-9]/g, '');
        contactAction = `
          <a href="https://wa.me/2${cleanPhone}" target="_blank" class="btn btn-sm btn-primary" style="background:#25D366;border-color:#25D366;">
            💬 واتساب
          </a>
          <button class="btn btn-sm btn-secondary" onclick="copyToClipboard('${contact}')">
            📞 نسخ الرقم
          </button>`;
      } else {
        contactAction = `
          <a href="mailto:${contact}" class="btn btn-sm btn-primary">
            ✉️ إرسال بريد
          </a>
          <button class="btn btn-sm btn-secondary" onclick="copyToClipboard('${contact}')">
            📋 نسخ
          </button>`;
      }
    }

    const uuid = (fb.uuid || '').trim();
    let inAppReplyBtn = '';
    if (uuid) {
      const safeModel = (fb.deviceModel || '').replace(/'/g, "\\'");
      const safeContact = contact.replace(/'/g, "\\'");
      const safeMsg = (fb.message || '').replace(/'/g, "\\'").replace(/\n/g, ' ');
      inAppReplyBtn = `
        <button class="btn btn-sm btn-primary" onclick="window.openInAppAlertModal('${uuid}', '${safeModel}', '${safeContact}', '${safeMsg}')">
          🔔 رد داخل التطبيق
        </button>`;
    }

    const actionsHtml = (inAppReplyBtn || contactAction) ? `
      <div class="feedback-actions">
        ${inAppReplyBtn}
        ${contactAction}
      </div>` : '';

    return `
      <div class="feedback-card">
        <div class="feedback-card-header">
          <div style="display:flex; align-items:center; gap:8px;">
            <span class="badge ${typeClass} feedback-type-badge">${fb.type || 'رأي'}</span>
            <span style="font-size:0.75rem; color:var(--text-muted);">${formatRelativeTime(fb.createdAt)}</span>
          </div>
          <button class="btn btn-secondary btn-sm" onclick="window.handleDeleteFeedback('${fb.id}')" style="color:var(--color-danger); border-color:rgba(239,68,68,0.25); padding:2px 8px; font-size:0.75rem;" title="حذف هذا الاقتراح">
            🗑️
          </button>
        </div>

        <div class="feedback-body">
          "${escapeHtml(fb.message || '')}"
        </div>

        <div class="feedback-meta">
          <div>📱 <strong>الجهاز:</strong> ${fb.deviceModel || 'Unknown Device'}</div>
          <div>📞 <strong>التواصل:</strong> ${contact ? `<span style="color:var(--text-primary); font-weight:600;">${contact}</span>` : '<span style="color:var(--text-muted);">غير متوفر</span>'}</div>
        </div>

        ${actionsHtml}
      </div>
    `;
  }).join('');
}

// ─── RENDER USERS TAB ────────────────────────────────────────────────────────

function renderUsersTab() {
  const tbody = document.getElementById('users-tbody');
  const countEl = document.getElementById('filtered-users-count');
  if (!tbody) return;

  const filtered = window.FilterEngine.filterUsers(
    window.appState.users,
    window.appState.userFilters
  );

  if (countEl) countEl.textContent = `${filtered.length} حساب`;

  if (filtered.length === 0) {
    tbody.innerHTML = `
      <tr>
        <td colspan="5" style="text-align: center; padding: 2.5rem; color: var(--text-muted);">
          👥 لا توجد حسابات مسجلة مطابقة للبحث
        </td>
      </tr>`;
    return;
  }

  tbody.innerHTML = filtered.map((u) => {
    const rawKey = u.id || '';
    const email = u.email || rawKey.replace(/,/g, '.');
    const subDate = u.subscriptionDate ? u.subscriptionDate.split('T')[0] : (u.registeredAt ? u.registeredAt.split('T')[0] : 'غير مسجل');
    const expDate = u.subscriptionExpiryDate ? u.subscriptionExpiryDate.split('T')[0] : 'غير محدد';

    const isExpired = u.subscriptionExpiryDate && new Date(u.subscriptionExpiryDate) < new Date();
    const statusLabel = isExpired ? 'منتهي 🔴' : (u.status || 'نشط 🟢');
    const statusBadgeClass = isExpired ? 'badge-neutral' : (u.status === 'معلق' ? 'badge-warning' : 'badge-success');

    return `
      <tr>
        <td><strong>${escapeHtml(email)}</strong></td>
        <td><code>${escapeHtml(u.deviceToken || 'غير مرتبط')}</code></td>
        <td>
          <span style="font-weight:600; color:var(--accent-primary);">📅 ${subDate}</span>
        </td>
        <td>
          <span style="color:var(--text-muted); font-size:0.85rem;">⏳ ${expDate}</span>
        </td>
        <td>
          <span class="badge ${statusBadgeClass}"><span class="badge-dot"></span> ${statusLabel}</span>
        </td>
        <td><span class="badge badge-purple">${escapeHtml(u.plan || 'سنوي 👑')}</span></td>
        <td>
          <div style="display:flex; gap:0.4rem;">
            <button class="btn btn-secondary btn-sm" onclick="openEditUserModal('${escapeHtml(rawKey)}')" title="تعديل تاريخ الاشتراك والترخيص">
              ✏️ تعديل
            </button>
            <button class="btn btn-secondary btn-sm" onclick="handleDeleteUser('${escapeHtml(rawKey)}')" style="color:var(--color-danger); border-color:rgba(239,68,68,0.25);" title="حذف الحساب من قاعدة البيانات">
              🗑️
            </button>
          </div>
        </td>
      </tr>
    `;
  }).join('');
}

// ─── USER SUBSCRIPTION MODAL & ACTIONS ───────────────────────────────────────

function setupUserModalActions() {
  const modal = document.getElementById('user-modal');
  const openBtn = document.getElementById('open-add-user-modal-btn');
  const closeBtn = document.getElementById('close-user-modal-btn');
  const form = document.getElementById('user-subscription-form');
  const clearTokenBtn = document.getElementById('usr-clear-token-btn');

  if (openBtn) {
    openBtn.addEventListener('click', () => {
      openAddUserModal();
    });
  }

  if (closeBtn && modal) {
    closeBtn.addEventListener('click', () => {
      modal.classList.remove('show');
    });
  }

  if (clearTokenBtn) {
    clearTokenBtn.addEventListener('click', () => {
      const tokenInput = document.getElementById('usr-modal-token');
      if (tokenInput) tokenInput.value = '';
    });
  }

  if (form) {
    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      const submitBtn = form.querySelector('button[type="submit"]');
      submitBtn.disabled = true;
      submitBtn.textContent = 'جارٍ الحفظ...';

      try {
        const key = document.getElementById('usr-modal-key').value;
        const email = document.getElementById('usr-modal-email').value;
        const subDate = document.getElementById('usr-modal-sub-date').value;
        const expDate = document.getElementById('usr-modal-exp-date').value;
        const plan = document.getElementById('usr-modal-plan').value;
        const status = document.getElementById('usr-modal-status').value;
        const deviceToken = document.getElementById('usr-modal-token').value;

        const updated = await window.firebaseService.saveUser({
          key,
          email,
          subscriptionDate: subDate,
          subscriptionExpiryDate: expDate,
          plan,
          status,
          deviceToken
        });

        // Update local state
        const targetKey = key || email.replace(/\./g, ',');
        const usersObj = { ...window.appState.users.reduce((acc, cur) => { acc[cur.id] = cur; return acc; }, {}) };
        usersObj[targetKey] = { id: targetKey, ...updated };
        window.appState.setUsers(usersObj);

        modal.classList.remove('show');
        showToast('تم حفظ تاريخ الاشتراك وبيانات المستخدم بنجاح في Firebase 👑');
      } catch (err) {
        alert('حدث خطأ أثناء الحفظ: ' + err.message);
      } finally {
        submitBtn.disabled = false;
        submitBtn.textContent = '💾 حفظ بيانات الاشتراك في Firebase';
      }
    });
  }
}

function openAddUserModal() {
  const modal = document.getElementById('user-modal');
  if (!modal) return;

  document.getElementById('user-modal-title').textContent = '➕ تسجيل مستخدم وتحديد الاشتراك';
  document.getElementById('usr-modal-key').value = '';
  document.getElementById('usr-modal-email').value = '';
  document.getElementById('usr-modal-email').removeAttribute('readonly');

  const today = new Date().toISOString().split('T')[0];
  const nextYear = new Date(Date.now() + 365 * 24 * 60 * 60 * 1000).toISOString().split('T')[0];

  document.getElementById('usr-modal-sub-date').value = today;
  document.getElementById('usr-modal-exp-date').value = nextYear;
  document.getElementById('usr-modal-plan').value = 'سنوي 👑';
  document.getElementById('usr-modal-status').value = 'نشط';
  document.getElementById('usr-modal-token').value = '';

  modal.classList.add('show');
}
window.openAddUserModal = openAddUserModal;

function openEditUserModal(userKey) {
  const modal = document.getElementById('user-modal');
  if (!modal) return;

  const user = window.appState.users.find(u => u.id === userKey);
  if (!user) return;

  document.getElementById('user-modal-title').textContent = '✏️ تعديل اشتراك: ' + (user.email || userKey.replace(/,/g, '.'));
  document.getElementById('usr-modal-key').value = userKey;
  document.getElementById('usr-modal-email').value = user.email || userKey.replace(/,/g, '.');
  document.getElementById('usr-modal-email').setAttribute('readonly', 'true');

  const subDate = user.subscriptionDate ? user.subscriptionDate.split('T')[0] : (user.registeredAt ? user.registeredAt.split('T')[0] : new Date().toISOString().split('T')[0]);
  let expDate = user.subscriptionExpiryDate ? user.subscriptionExpiryDate.split('T')[0] : '';
  if (!expDate && subDate) {
    const d = new Date(subDate);
    d.setFullYear(d.getFullYear() + 1);
    expDate = d.toISOString().split('T')[0];
  }

  document.getElementById('usr-modal-sub-date').value = subDate;
  document.getElementById('usr-modal-exp-date').value = expDate;
  document.getElementById('usr-modal-plan').value = user.plan || 'سنوي 👑';
  document.getElementById('usr-modal-status').value = user.status || 'نشط';
  document.getElementById('usr-modal-token').value = user.deviceToken || '';

  modal.classList.add('show');
}
window.openEditUserModal = openEditUserModal;

// ─── IN-APP ALERTS MODAL ACTIONS ───────────────────────────────────────────

function setupInAppAlertModalActions() {
  const modal = document.getElementById('in-app-alert-modal');
  const closeXBtn = document.getElementById('close-alert-x-btn');
  const closeBtn = document.getElementById('close-alert-modal-btn');
  const openBroadcastBtn = document.getElementById('open-broadcast-modal-btn');
  const form = document.getElementById('in-app-alert-form');

  if (openBroadcastBtn) {
    openBroadcastBtn.addEventListener('click', () => {
      openBroadcastAlertModal();
    });
  }

  const closeModal = () => {
    if (modal) modal.classList.remove('show');
  };

  if (closeXBtn) closeXBtn.addEventListener('click', closeModal);
  if (closeBtn) closeBtn.addEventListener('click', closeModal);

  if (modal) {
    modal.addEventListener('click', (e) => {
      if (e.target === modal) closeModal();
    });
  }

  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && modal && modal.classList.contains('show')) {
      closeModal();
    }
  });

  if (form) {
    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      const submitBtn = document.getElementById('alert-submit-btn');
      submitBtn.disabled = true;
      submitBtn.textContent = 'جارٍ الإرسال... ⏳';

      try {
        const uuid = document.getElementById('alert-target-uuid').value;
        const isBroadcast = document.getElementById('alert-is-broadcast').value === 'true';
        const title = (document.getElementById('alert-title-input').value || '').trim();
        const message = (document.getElementById('alert-message-input').value || '').trim();

        await window.firebaseService.sendInAppAlert({
          uuid,
          isBroadcast,
          title,
          message,
          type: 'feature',
          actionText: 'حسناً'
        });

        // If running via local dashboard_server.js, also trigger free FCM Push Notification
        let pushStatusMsg = '';
        if (window.location.hostname === 'localhost' || window.location.hostname === '127.0.0.1') {
          try {
            let pushBody = null;
            if (isBroadcast) {
              pushBody = { topic: 'all_users', title, body: message };
            } else {
              const targetDev = (window.appState.devices || []).find(d => d.uuid === uuid);
              if (targetDev && targetDev.fcmToken) {
                pushBody = { token: targetDev.fcmToken, title, body: message };
              }
            }
            if (pushBody) {
              const pushRes = await fetch('/api/send-push', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(pushBody)
              });
              const pushJson = await pushRes.json();
              if (pushRes.ok && pushJson.ok) {
                pushStatusMsg = ' + إشعار Push 🔔';
              } else if (pushJson.error) {
                console.warn('Local Push notice:', pushJson.error);
              }
            }
          } catch (_) {}
        }

        closeModal();
        showToast(
          (isBroadcast
            ? 'تم إرسال الإعلان العام لجميع المستخدمين بنجاح! 📢'
            : 'تم إرسال التنبيه للمستخدم بنجاح! 🚀') + pushStatusMsg
        );
        form.reset();
        if (currentFeedbackSubTab === 'sent') {
          renderSentAlertsTab();
        }
      } catch (err) {
        console.error('Error sending in-app alert:', err);
        alert('تعذر إرسال التنبيه: ' + (err.message || err));
      } finally {
        submitBtn.disabled = false;
        submitBtn.textContent = 'إرسال 🚀';
      }
    });
  }
}

function openInAppAlertModal(uuid, deviceModel, contact, feedbackMsg) {
  const modal = document.getElementById('in-app-alert-modal');
  if (!modal) return;

  const titleEl = document.getElementById('alert-modal-title');
  const subtitleEl = document.getElementById('alert-modal-subtitle');
  if (titleEl) titleEl.textContent = feedbackMsg ? 'رد على المستخدم 💬' : 'إرسال إشعار وتنبيه للمستخدم 🔔';

  const details = [deviceModel, contact].filter(Boolean).join(' • ');
  if (subtitleEl) subtitleEl.textContent = details ? `📱 ${details}` : '';

  document.getElementById('alert-target-uuid').value = uuid || '';
  document.getElementById('alert-is-broadcast').value = 'false';

  if (feedbackMsg) {
    document.getElementById('alert-title-input').value = 'رد على اقتراحك 💡';
    document.getElementById('alert-message-input').value =
      `أهلاً بك، بخصوص اقتراحك (${feedbackMsg}): تم توفيره بنجاح في التحديث الأخير للتطبيق!`;
  } else {
    document.getElementById('alert-title-input').value = '';
    document.getElementById('alert-message-input').value = '';
  }

  modal.classList.add('show');
}
window.openInAppAlertModal = openInAppAlertModal;

function openBroadcastAlertModal() {
  const modal = document.getElementById('in-app-alert-modal');
  if (!modal) return;

  const titleEl = document.getElementById('alert-modal-title');
  const subtitleEl = document.getElementById('alert-modal-subtitle');
  if (titleEl) titleEl.textContent = 'إعلان عام لجميع المستخدمين 📢';
  if (subtitleEl) subtitleEl.textContent = 'سيصل لجميع المستخدمين عند فتح التطبيق';

  document.getElementById('alert-target-uuid').value = '';
  document.getElementById('alert-is-broadcast').value = 'true';

  document.getElementById('alert-title-input').value = 'تحديث جديد متوفر في عُمَّالي 🚀';
  document.getElementById('alert-message-input').value = 'تم إضافة ميزات جديدة وتحسينات هامة. حدّث التطبيق الآن للاستمتاع بأحدث الأدوات!';

  modal.classList.add('show');
}
window.openBroadcastAlertModal = openBroadcastAlertModal;

// ─── DELETE HANDLERS ─────────────────────────────────────────────────────────

async function handleDeleteUser(userKey) {
  const display = userKey.replace(/,/g, '.');
  if (!confirm(`هل أنت متأكد من حذف الحساب "${display}" نهائياً من قاعدة بيانات Firebase؟`)) return;
  try {
    await window.firebaseService.deleteUser(userKey);
    showToast(`تم حذف الحساب "${display}" بنجاح 🗑️`);
    const newUsers = window.appState.users.filter(u => (u.id || '') !== userKey);
    window.appState.setUsers(newUsers.reduce((acc, cur) => { acc[cur.id] = cur; return acc; }, {}));
  } catch (err) {
    alert('فشل حذف الحساب: ' + err.message);
  }
}
window.handleDeleteUser = handleDeleteUser;

async function handleDeleteDevice(uuid) {
  if (!confirm(`هل أنت متأكد من حذف هذا الجهاز (${uuid.substring(0, 8)}...) نهائياً من قاعدة البيانات؟`)) return;
  try {
    await window.firebaseService.deleteDevice(uuid);
    showToast(`تم حذف الجهاز بنجاح 🗑️`);
    const newDevs = window.appState.devices.filter(d => (d.uuid || d.id) !== uuid);
    window.appState.setDevices(newDevs.reduce((acc, cur) => { acc[cur.uuid || cur.id] = cur; return acc; }, {}));
  } catch (err) {
    alert('فشل حذف الجهاز: ' + err.message);
  }
}
window.handleDeleteDevice = handleDeleteDevice;

async function handleDeleteFeedback(id) {
  if (!confirm('هل أنت متأكد من حذف هذا الاقتراح/الملاحظة نهائياً من قاعدة البيانات؟')) return;
  try {
    await window.firebaseService.deleteFeedback(id);
    showToast('تم حذف الاقتراح بنجاح 🗑️');
    const newFbs = window.appState.feedbacks.filter(f => (f.id || f.key) !== id);
    window.appState.setFeedbacks(newFbs.reduce((acc, cur) => { acc[cur.id || cur.key] = cur; return acc; }, {}));
  } catch (err) {
    alert('فشل حذف الاقتراح: ' + err.message);
  }
}
window.handleDeleteFeedback = handleDeleteFeedback;

// ─── SENT ALERTS MANAGEMENT (الرسائل والتنبيهات المرسلة) ─────────────────────

let currentFeedbackSubTab = 'incoming';

function switchFeedbackSubTab(subTab) {
  currentFeedbackSubTab = subTab;
  const inContainer = document.getElementById('incoming-feedbacks-container');
  const sentContainer = document.getElementById('sent-alerts-container');
  const inBtn = document.getElementById('subtab-incoming-btn');
  const sentBtn = document.getElementById('subtab-sent-btn');

  if (subTab === 'sent') {
    if (inContainer) inContainer.style.display = 'none';
    if (sentContainer) sentContainer.style.display = 'block';
    if (inBtn) inBtn.classList.remove('active');
    if (sentBtn) sentBtn.classList.add('active');
    renderSentAlertsTab();
  } else {
    if (inContainer) inContainer.style.display = 'block';
    if (sentContainer) sentContainer.style.display = 'none';
    if (inBtn) inBtn.classList.add('active');
    if (sentBtn) sentBtn.classList.remove('active');
  }
}
window.switchFeedbackSubTab = switchFeedbackSubTab;

async function renderSentAlertsTab() {
  const tbody = document.getElementById('sent-alerts-tbody');
  const countEl = document.getElementById('sent-alerts-count');
  if (!tbody) return;

  tbody.innerHTML = '<tr><td colspan="7" style="text-align:center; padding:2rem; color:var(--text-muted);">جاري تحميل الرسائل والتنبيهات المرسلة... ⏳</td></tr>';

  try {
    const sentAlerts = await window.firebaseService.fetchSentAlerts();
    if (countEl) countEl.textContent = sentAlerts.length;

    if (sentAlerts.length === 0) {
      tbody.innerHTML = '<tr><td colspan="7" style="text-align:center; padding:2rem; color:var(--text-muted);">لا توجد أي رسائل أو تنبيهات مرسلة حتى الآن 📭</td></tr>';
      return;
    }

    tbody.innerHTML = sentAlerts.map(alert => {
      const isBroadcast = alert.isBroadcast === true || alert.targetUuid === 'all';
      const typeBadge = isBroadcast
        ? '<span class="badge badge-purple">📢 إعلان عام</span>'
        : '<span class="badge badge-info">🔔 رد مخصص</span>';

      const targetHtml = isBroadcast
        ? '<span style="font-weight:600; color:var(--color-purple);">جميع المستخدمين</span>'
        : `<button class="btn btn-secondary btn-sm" onclick="copyToClipboard('${alert.targetUuid}')" title="نسخ المعرف">
            <code>${(alert.targetUuid || '').substring(0, 8)}...</code> 📋
          </button>`;

      const statusBadge = alert.isRead
        ? '<span class="badge badge-success">🟢 تمت القراءة</span>'
        : '<span class="badge badge-warning">⏳ بانتظار الفتح</span>';

      const safeTitle = escapeHtml(alert.title || '');
      const safeMsg = escapeHtml(alert.message || '');
      const timeStr = formatRelativeTime(alert.createdAt);

      return `
        <tr>
          <td>${typeBadge}</td>
          <td>${targetHtml}</td>
          <td><strong>${safeTitle}</strong></td>
          <td style="max-width:320px; white-space:pre-wrap; font-size:0.85rem;">${safeMsg}</td>
          <td><span title="${alert.createdAt || ''}">${timeStr}</span></td>
          <td>${statusBadge}</td>
          <td>
            <button class="btn btn-secondary btn-sm" onclick="window.handleDeleteSentAlert('${alert.id}', '${alert.targetUuid}', ${isBroadcast})" style="color:var(--color-danger); border-color:rgba(239,68,68,0.25);" title="حذف وإلغاء التنبيه">
              🗑️
            </button>
          </td>
        </tr>
      `;
    }).join('');
  } catch (err) {
    tbody.innerHTML = `<tr><td colspan="7" style="text-align:center; padding:2rem; color:var(--color-danger);">فشل تحميل الرسائل: ${escapeHtml(err.message)}</td></tr>`;
  }
}
window.renderSentAlertsTab = renderSentAlertsTab;

async function handleDeleteSentAlert(id, targetUuid, isBroadcast) {
  if (!confirm('هل أنت متأكد من حذف هذه الرسالة المرسلة؟ لن تظهر للمستخدم مرة أخرى.')) return;
  try {
    await window.firebaseService.deleteSentAlert(id, targetUuid, isBroadcast);
    showToast('تم حذف الرسالة بنجاح 🗑️');
    renderSentAlertsTab();
  } catch (err) {
    alert('فشل حذف الرسالة: ' + err.message);
  }
}
window.handleDeleteSentAlert = handleDeleteSentAlert;

// ─── EXPORT ACTIONS (CSV) ────────────────────────────────────────────────────

function setupExportActions() {
  const exportDevBtn = document.getElementById('export-devices-csv');
  if (exportDevBtn) {
    exportDevBtn.addEventListener('click', () => {
      const filtered = window.FilterEngine.filterDevices(
        window.appState.devices,
        window.appState.deviceFilters
      );
      exportToCsv('devices_report.csv', [
        ['UUID', 'Device Model', 'Country', 'App Version', 'Language', 'Currency', 'OS Version', 'Is Subscribed', 'Is Trial', 'Remaining Trial Days', 'Backup Email', 'Backup Count', 'Backup Frequency', 'Last Backup Date', 'Last Backup Status', 'Backup Size (Bytes)', 'Employees', 'Projects', 'Attendance Records', 'First Seen', 'Last Seen'],
        ...filtered.map(d => [
          d.uuid,
          d.deviceModel,
          d.countryCode || 'Unknown',
          d.appVersion || 'Unknown',
          d.appLanguage || 'ar',
          d.currency || 'EGP',
          d.osVersion,
          d.isSubscribed ? 'Yes' : 'No',
          d.isTrial ? 'Yes' : 'No',
          d.isSubscribed ? 0 : (d.remainingTrialDays !== undefined && d.remainingTrialDays !== null ? d.remainingTrialDays : ''),
          d.backupEmail || '',
          d.backupCount || 0,
          d.backupFrequency || 'weekly',
          d.lastBackupDate || '',
          d.lastBackupStatus || '',
          d.backupSizeBytes || 0,
          d.employeeCount,
          d.projectsCount,
          d.attendanceCount || 0,
          d.firstSeen,
          d.lastSeen
        ])
      ]);
      showToast('تم تصدير تقرير الأجهزة إلى CSV 📁');
    });
  }

  const exportFbBtn = document.getElementById('export-feedbacks-csv');
  if (exportFbBtn) {
    exportFbBtn.addEventListener('click', () => {
      const filtered = window.FilterEngine.filterFeedbacks(
        window.appState.feedbacks,
        window.appState.feedbackFilters
      );
      exportToCsv('feedbacks_report.csv', [
        ['Type', 'Message', 'Contact', 'Device Model', 'Created At'],
        ...filtered.map(f => [
          f.type,
          f.message,
          f.contactInfo,
          f.deviceModel,
          f.createdAt
        ])
      ]);
      showToast('تم تصدير تقرير المقترحات إلى CSV 📁');
    });
  }
}

function exportToCsv(filename, rows) {
  const processRow = row => row.map(val => `"${(val || '').toString().replace(/"/g, '""')}"`).join(',');
  const csvContent = "\uFEFF" + rows.map(processRow).join('\r\n');
  const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' });
  const link = document.createElement('a');
  link.href = URL.createObjectURL(blob);
  link.setAttribute('download', filename);
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
}

// ─── HELPERS ─────────────────────────────────────────────────────────────────

const COUNTRY_NAMES_AR = {
  EG: 'مصر', SA: 'السعودية', AE: 'الإمارات', KW: 'الكويت', QA: 'قطر',
  OM: 'عُمان', BH: 'البحرين', IQ: 'العراق', JO: 'الأردن', LY: 'ليبيا',
  DZ: 'الجزائر', MA: 'المغرب', TN: 'تونس', SD: 'السودان', YE: 'اليمن',
  LB: 'لبنان', SY: 'سوريا', PS: 'فلسطين', US: 'أمريكا', GB: 'بريطانيا',
  DE: 'ألمانيا', FR: 'فرنسا', IT: 'إيطاليا', ES: 'إسبانيا', TR: 'تركيا',
  CA: 'كندا', AU: 'أستراليا', CH: 'سويسرا', RU: 'روسيا', CN: 'الصين',
  JP: 'اليابان', IN: 'الهند', PK: 'باكستان', BD: 'بنغلاديش', PH: 'الفلبين',
  MY: 'ماليزيا', ID: 'إندونيسيا', BR: 'البرازيل', ZA: 'جنوب أفريقيا',
  NL: 'هولندا', SE: 'السويد', NO: 'النرويج', AT: 'النمسا', BE: 'بلجيكا'
};

function getCountryFlagEmoji(code) {
  if (!code || code.length !== 2) return '🌍';
  const upper = code.toUpperCase();
  return String.fromCodePoint(...[...upper].map(c => 127397 + c.charCodeAt(0)));
}

function getCountryNameAr(code) {
  if (!code) return '';
  const upper = code.toUpperCase();
  if (COUNTRY_NAMES_AR[upper]) return COUNTRY_NAMES_AR[upper];
  try {
    const regionNames = new Intl.DisplayNames(['ar'], { type: 'region' });
    return regionNames.of(upper) || upper;
  } catch (_) {
    return upper;
  }
}
window.getCountryNameAr = getCountryNameAr;

function formatBackupCell(dev) {
  const email = (dev.backupEmail || '').trim();
  const count = Number(dev.backupCount || 0);
  const freqMap = { daily: 'يومي', weekly: 'أسبوعي', monthly: 'شهري', off: 'متوقف' };
  const freqLabel = freqMap[dev.backupFrequency || 'weekly'] || 'أسبوعي';
  const lastDate = dev.lastBackupDate ? formatRelativeTime(dev.lastBackupDate) : '';
  const sizeKb = dev.backupSizeBytes ? `${Math.max(1, Math.round(Number(dev.backupSizeBytes) / 1024))} KB` : '';

  let statusIcon = '';
  if (dev.lastBackupStatus === 'complete') statusIcon = '✅';
  else if (dev.lastBackupStatus === 'needs_attention' || dev.lastBackupStatus === 'failed') statusIcon = '⚠️';

  if (!email && count === 0 && !lastDate) {
    return '<span style="color:var(--text-muted); font-size:0.75rem;">غير مربوط</span>';
  }

  return `
    ${email ? `<div style="font-size:0.74rem; font-weight:600; color:var(--text-primary); direction:ltr; text-align:right;">📧 ${escapeHtml(email)}</div>` : '<div style="font-size:0.72rem; color:var(--text-muted);">بريد غير مسجل</div>'}
    <div style="font-size:0.7rem; color:var(--text-muted); margin-top:2px;">
      🔄 <strong>${count}</strong> مرة • ${freqLabel} ${statusIcon}
    </div>
    ${(lastDate || sizeKb) ? `<div style="font-size:0.68rem; color:var(--text-muted);">${lastDate}${lastDate && sizeKb ? ' • ' : ''}${sizeKb}</div>` : ''}
  `;
}

function formatCountryBadge(countryCode, currency) {
  if (!countryCode) {
    return `<span style="color:var(--text-muted); font-size:0.8rem;">🌍 غير محدد</span>${currency ? `<div style="font-size:0.68rem; color:var(--text-muted);">${escapeHtml(currency)}</div>` : ''}`;
  }
  const upper = countryCode.toUpperCase();
  const flag = getCountryFlagEmoji(upper);
  const name = getCountryNameAr(upper);
  return `
    <span class="badge" style="background:rgba(255,255,255,0.06); font-size:0.78rem;">${flag} ${escapeHtml(name)}</span>
    ${currency ? `<div style="font-size:0.68rem; color:var(--text-muted); margin-top:2px;">💱 ${escapeHtml(currency)}</div>` : ''}
  `;
}

function formatRelativeTime(dateStr) {
  if (!dateStr) return 'غير محدد';
  const date = new Date(dateStr);
  const now = new Date();
  const diffSec = Math.floor((now - date) / 1000);

  if (diffSec < 60) return 'الآن';
  if (diffSec < 3600) return `منذ ${Math.floor(diffSec / 60)} دقيقة`;
  if (diffSec < 86400) return `منذ ${Math.floor(diffSec / 3600)} ساعة`;
  if (diffSec < 86400 * 7) return `منذ ${Math.floor(diffSec / 86400)} يوم`;
  return date.toLocaleDateString('ar-EG', { month: 'short', day: 'numeric' });
}

function updateSyncTimestamp() {
  const timeEl = document.getElementById('last-sync-time');
  if (timeEl) {
    const now = new Date();
    timeEl.textContent = now.toLocaleTimeString('ar-EG', { hour: '2-digit', minute: '2-digit', second: '2-digit' });
  }
}

function copyToClipboard(text) {
  navigator.clipboard.writeText(text).then(() => {
    showToast(`تم النسخ: ${text.substring(0, 20)}... 📋`);
  });
}
window.copyToClipboard = copyToClipboard;

function showToast(msg) {
  const container = document.getElementById('toast-container');
  if (!container) return;
  const toast = document.createElement('div');
  toast.className = 'toast';
  toast.innerHTML = `<span>ℹ️</span> <span>${msg}</span>`;
  container.appendChild(toast);
  setTimeout(() => {
    toast.style.opacity = '0';
    setTimeout(() => toast.remove(), 250);
  }, 3000);
}

function escapeHtml(str) {
  return (str || '').replace(/[&<>"']/g, m => ({
    '&': '&amp;',
    '<': '&lt;',
    '>': '&gt;',
    '"': '&quot;',
    "'": '&#39;'
  })[m]);
}

// ─── WHAT'S NEW SECTION CONTROLLER ───────────────────────────────────────────

function setupWhatsNewActions() {
  const form = document.getElementById('whatsnew-form');
  const dateInput = document.getElementById('wn-date');
  if (dateInput && !dateInput.value) {
    dateInput.value = new Date().toISOString().split('T')[0];
  }

  if (form) {
    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      const version = document.getElementById('wn-version').value.trim();
      const tag = document.getElementById('wn-tag').value;
      const title = document.getElementById('wn-title').value.trim();
      const date = document.getElementById('wn-date').value;
      const description = document.getElementById('wn-description').value.trim();
      const featuresRaw = document.getElementById('wn-features').value.trim();
      const isHighlight = document.getElementById('wn-highlight').checked;

      const features = featuresRaw
        .split('\n')
        .map(f => f.replace(/^[•\-\*]\s*/, '').trim())
        .filter(f => f.length > 0);

      const submitBtn = document.getElementById('btn-save-whatsnew');
      if (submitBtn) {
        submitBtn.disabled = true;
        submitBtn.textContent = 'جارٍ النشر للتطبيق...';
      }

      try {
        const item = {
          id: 'v' + version.replace(/[^a-zA-Z0-9]/g, '_') + '_' + Date.now(),
          version,
          tag,
          title,
          date,
          description,
          features,
          isHighlight
        };

        if (window.appState.isDemoMode) {
          window.mockData.whats_new[item.id] = item;
          window.appState.setWhatsNew(window.mockData.whats_new);
        } else {
          await window.firebaseService.saveWhatsNew(item);
          const liveWn = await window.firebaseService.fetchWhatsNew();
          window.appState.setWhatsNew(liveWn);
        }

        form.reset();
        if (dateInput) dateInput.value = new Date().toISOString().split('T')[0];
        document.getElementById('wn-highlight').checked = true;
        showToast('تم نشر التحديث بنجاح! سيظهر في قسم "ما الجديد؟" داخل التطبيق 🚀');
      } catch (err) {
        alert('حدث خطأ أثناء النشر: ' + err.message);
      } finally {
        if (submitBtn) {
          submitBtn.disabled = false;
          submitBtn.textContent = '🚀 نشر التحديث للتطبيق فوراً';
        }
      }
    });
  }

  const clearAllBtn = document.getElementById('btn-clear-all-whatsnew');
  if (clearAllBtn) {
    clearAllBtn.addEventListener('click', async () => {
      if (!confirm('هل تريد بالتأكيد إزالة كافة التحديثات؟\nعند إزالتها، سيختفي قسم "ما الجديد والتحديثات" تلقائياً من التطبيق لدى جميع المستخدمين.')) return;
      try {
        if (window.appState.isDemoMode) {
          window.mockData.whats_new = {};
          window.appState.setWhatsNew({});
        } else {
          await window.firebaseService.clearAllWhatsNew();
          window.appState.setWhatsNew({});
        }
        showToast('تمت إزالة كافة التحديثات وإخفاء القسم من التطبيق 🗑️');
      } catch (err) {
        alert('فشل الإزالة: ' + err.message);
      }
    });
  }
}

function renderWhatsNewCards(state) {
  const container = document.getElementById('whatsnew-cards-container');
  const countEl = document.getElementById('whatsnew-count');
  if (!container) return;

  const items = state.whatsNew || [];
  if (countEl) countEl.textContent = items.length;

  if (items.length === 0) {
    container.innerHTML = `
      <div style="background:var(--bg-card); padding:2.5rem; border-radius:var(--radius-lg); text-align:center; color:var(--text-secondary); border:1px dashed var(--border-color);">
        <div style="font-size:2.5rem; margin-bottom:0.75rem;">🚀</div>
        <h4 style="font-size:1.1rem; color:var(--text-primary); margin-bottom:0.5rem;">لا توجد تحديثات منشورة حالياً</h4>
        <p style="font-size:0.85rem; line-height:1.6; color:var(--color-success); font-weight:600;">
          💡 تم إخفاء قسم "ما الجديد والتحديثات" تلقائياً من التطبيق لدى المستخدمين لعدم وجود أي تحديثات.
        </p>
        <p style="font-size:0.8rem; margin-top:0.5rem; color:var(--text-muted);">
          بمجرد كتابة ونشر تحديث جديد من النموذج على اليمين، سيظهر القسم فوراً داخل التطبيق.
        </p>
      </div>
    `;
    return;
  }

  container.innerHTML = items.map((item, index) => {
    const isLatest = index === 0;
    const featuresList = (item.features || []).map(f => `
      <li style="display:flex; align-items:flex-start; gap:0.5rem; margin-bottom:0.4rem; font-size:0.85rem; color:var(--text-primary);">
        <span style="color:var(--color-success); font-weight:bold;">✔</span>
        <span>${escapeHtml(f)}</span>
      </li>
    `).join('');

    return `
      <div class="chart-card" style="border:${isLatest ? '1.5px solid var(--accent-primary)' : '1px solid var(--border-color)'}; position:relative;">
        <div style="display:flex; justify-content:space-between; align-items:flex-start; gap:0.5rem; margin-bottom:0.6rem;">
          <div style="display:flex; align-items:center; gap:0.5rem; flex-wrap:wrap;">
            <span class="badge ${isLatest ? 'badge-primary' : 'badge-warning'}" style="font-size:0.75rem;">${escapeHtml(item.tag || 'ميزات جديدة 🚀')}</span>
            <span class="badge" style="background:var(--bg-input); font-size:0.75rem;">v${escapeHtml(item.version || '1.0')}</span>
            ${item.isHighlight ? '<span class="badge badge-success" style="font-size:0.75rem;">🌟 نافذة منبثقة</span>' : ''}
          </div>
          <div style="display:flex; align-items:center; gap:0.5rem;">
            <span style="font-size:0.75rem; color:var(--text-secondary);">${escapeHtml(item.date || '')}</span>
            <button class="btn btn-secondary btn-icon" style="color:var(--color-danger); width:32px; height:32px; padding:0;" title="حذف التحديث" onclick="handleDeleteWhatsNew('${item.id}')">
              🗑️
            </button>
          </div>
        </div>

        <h4 style="font-size:1.05rem; font-weight:700; color:var(--text-primary); margin-bottom:0.4rem;">
          ${escapeHtml(item.title || '')}
        </h4>

        ${item.description ? `<p style="font-size:0.85rem; color:var(--text-secondary); margin-bottom:0.75rem; line-height:1.5;">${escapeHtml(item.description)}</p>` : ''}

        ${item.features && item.features.length ? `
          <div style="border-top:1px solid var(--border-color); padding-top:0.75rem; margin-top:0.5rem;">
            <ul style="list-style:none; padding:0; margin:0;">
              ${featuresList}
            </ul>
          </div>
        ` : ''}
      </div>
    `;
  }).join('');
}

window.handleDeleteWhatsNew = async function(id) {
  if (!confirm('هل أنت متأكد من حذف هذا التحديث؟ لن يظهر في التطبيق بعد الآن.')) return;

  try {
    if (window.appState.isDemoMode) {
      delete window.mockData.whats_new[id];
      window.appState.setWhatsNew(window.mockData.whats_new);
    } else {
      await window.firebaseService.deleteWhatsNew(id);
      const liveWn = await window.firebaseService.fetchWhatsNew();
      window.appState.setWhatsNew(liveWn);
    }
    showToast('تم حذف التحديث بنجاح 🗑️');
  } catch (err) {
    alert('فشل الحذف: ' + err.message);
  }
};
