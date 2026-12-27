import { getCurrentWindow } from '@tauri-apps/api/window'
import { computed, reactive, ref, watch } from 'vue'

const STORAGE_KEY = 'modrinth:custom-gif-icon-settings'

export interface GifIconSettings {
	enableAnimatedGifIcons: boolean
	pauseWhenUnfocused: boolean
	sidebarAnimateOnlySelected: boolean
	sidebarAnimateOnHover: boolean
	libraryAnimateOnlyOnHover: boolean
	syncAllGifIcons: boolean
}

const DEFAULT_SETTINGS: GifIconSettings = {
	enableAnimatedGifIcons: true,
	pauseWhenUnfocused: true,
	sidebarAnimateOnlySelected: true,
	sidebarAnimateOnHover: true,
	libraryAnimateOnlyOnHover: true,
	syncAllGifIcons: false,
}

function loadSettings(): GifIconSettings {
	try {
		const raw = window.localStorage.getItem(STORAGE_KEY)
		if (!raw) return { ...DEFAULT_SETTINGS }
		const parsed = JSON.parse(raw) as Partial<GifIconSettings>
		return {
			enableAnimatedGifIcons:
				typeof parsed.enableAnimatedGifIcons === 'boolean'
					? parsed.enableAnimatedGifIcons
					: DEFAULT_SETTINGS.enableAnimatedGifIcons,
			pauseWhenUnfocused:
				typeof parsed.pauseWhenUnfocused === 'boolean'
					? parsed.pauseWhenUnfocused
					: DEFAULT_SETTINGS.pauseWhenUnfocused,
			sidebarAnimateOnlySelected:
				typeof parsed.sidebarAnimateOnlySelected === 'boolean'
					? parsed.sidebarAnimateOnlySelected
					: DEFAULT_SETTINGS.sidebarAnimateOnlySelected,
			sidebarAnimateOnHover:
				typeof parsed.sidebarAnimateOnHover === 'boolean'
					? parsed.sidebarAnimateOnHover
					: DEFAULT_SETTINGS.sidebarAnimateOnHover,
			libraryAnimateOnlyOnHover:
				typeof parsed.libraryAnimateOnlyOnHover === 'boolean'
					? parsed.libraryAnimateOnlyOnHover
					: DEFAULT_SETTINGS.libraryAnimateOnlyOnHover,
			syncAllGifIcons:
				typeof parsed.syncAllGifIcons === 'boolean'
					? parsed.syncAllGifIcons
					: DEFAULT_SETTINGS.syncAllGifIcons,
		}
	} catch {
		return { ...DEFAULT_SETTINGS }
	}
}

const gifIconSettings = reactive<GifIconSettings>(loadSettings())

const isAppFocused = ref(typeof document === 'undefined' ? true : !document.hidden)

if (typeof window !== 'undefined') {
	let nativeFocused = typeof document === 'undefined' ? true : document.hasFocus()
	const syncFocus = () => {
		isAppFocused.value = nativeFocused && (typeof document === 'undefined' || !document.hidden)
	}

	let fallbackAttached = false
	const attachBrowserFallback = () => {
		if (fallbackAttached) return
		fallbackAttached = true
		window.addEventListener('focus', () => {
			nativeFocused = true
			syncFocus()
		})
		window.addEventListener('blur', () => {
			nativeFocused = false
			syncFocus()
		})
	}

	if (typeof document !== 'undefined') {
		document.addEventListener('visibilitychange', syncFocus)
	}

	try {
		const appWindow = getCurrentWindow()
		void appWindow
			.isFocused()
			.then((focused) => {
				nativeFocused = focused
				syncFocus()
			})
			.catch(() => {})
		void appWindow
			.onFocusChanged(({ payload }) => {
				nativeFocused = payload
				syncFocus()
			})
			.catch(() => attachBrowserFallback())
	} catch {
		attachBrowserFallback()
	}
}

const canAnimateGifIcons = computed(
	() =>
		gifIconSettings.enableAnimatedGifIcons &&
		(!gifIconSettings.pauseWhenUnfocused || isAppFocused.value),
)

watch(
	() =>
		[
			gifIconSettings.enableAnimatedGifIcons,
			gifIconSettings.pauseWhenUnfocused,
			gifIconSettings.sidebarAnimateOnlySelected,
			gifIconSettings.sidebarAnimateOnHover,
			gifIconSettings.libraryAnimateOnlyOnHover,
			gifIconSettings.syncAllGifIcons,
		] as const,
	([
		enableAnimatedGifIcons,
		pauseWhenUnfocused,
		sidebarAnimateOnlySelected,
		sidebarAnimateOnHover,
		libraryAnimateOnlyOnHover,
		syncAllGifIcons,
	]) => {
		try {
			window.localStorage.setItem(
				STORAGE_KEY,
				JSON.stringify({
					enableAnimatedGifIcons,
					pauseWhenUnfocused,
					sidebarAnimateOnlySelected,
					sidebarAnimateOnHover,
					libraryAnimateOnlyOnHover,
					syncAllGifIcons,
				}),
			)
		} catch {
			// Ignore storage errors (e.g. private mode or quota limits)
		}
	},
)

export function useGifIconSettings() {
	return gifIconSettings
}

export function useCanAnimateGifIcons() {
	return canAnimateGifIcons
}

export const ACTIVE_INSTANCE_GIF_SLOT = 'active'

let nextGifSlotId = 0

export function createGifSlotId(): number {
	nextGifSlotId += 1
	return nextGifSlotId
}

export function withGifSlot(url: string | null, slotId: number | string): string | null {
	if (!url || gifIconSettings.syncAllGifIcons) return url
	const separator = url.includes('?') ? '&' : '?'
	return `${url}${separator}gifSlot=${slotId}`
}
