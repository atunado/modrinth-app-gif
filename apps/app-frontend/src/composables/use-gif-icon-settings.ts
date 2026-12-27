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

const activeGifSyncEpoch = ref(0)
const globalToggleEpoch = ref(0)
const globalGifSyncEpochs = reactive<Record<string, number>>({})
let pendingActiveResync = false
const pendingGlobalResyncPaths = new Set<string>()

watch(
	() => gifIconSettings.syncAllGifIcons,
	(enabled) => {
		if (!enabled || typeof window === 'undefined') return
		window.requestAnimationFrame(() => {
			if (!gifIconSettings.syncAllGifIcons) return
			globalToggleEpoch.value += 1
		})
	},
)

export function resyncActiveInstanceGif() {
	if (typeof window === 'undefined' || pendingActiveResync) return
	pendingActiveResync = true
	window.requestAnimationFrame(() => {
		pendingActiveResync = false
		activeGifSyncEpoch.value += 1
	})
}

export function resyncGlobalGif(iconPath: string | null | undefined) {
	if (
		typeof window === 'undefined' ||
		!gifIconSettings.syncAllGifIcons ||
		!iconPath ||
		pendingGlobalResyncPaths.has(iconPath)
	) {
		return
	}
	pendingGlobalResyncPaths.add(iconPath)
	window.requestAnimationFrame(() => {
		pendingGlobalResyncPaths.delete(iconPath)
		if (!gifIconSettings.syncAllGifIcons) return
		globalGifSyncEpochs[iconPath] = (globalGifSyncEpochs[iconPath] ?? 0) + 1
	})
}

let nextGifSlotId = 0

export function createGifSlotId(): number {
	nextGifSlotId += 1
	return nextGifSlotId
}

export function withGifSlot(
	url: string | null,
	slotId: number | string,
	iconPath?: string | null,
): string | null {
	if (!url) return url
	const separator = url.includes('?') ? '&' : '?'
	if (gifIconSettings.syncAllGifIcons) {
		const epoch =
			(iconPath ? (globalGifSyncEpochs[iconPath] ?? 0) : 0) + globalToggleEpoch.value
		return `${url}${separator}gifSync=${epoch}`
	}
	if (slotId === ACTIVE_INSTANCE_GIF_SLOT) {
		return `${url}${separator}gifSlot=${slotId}&gifSync=${activeGifSyncEpoch.value}`
	}
	return `${url}${separator}gifSlot=${slotId}`
}

export function useGifAnimationSync(
	localGifIcon: () => string | undefined,
	shouldAnimate: () => boolean,
	slotId: () => number | string,
) {
	watch(
		[localGifIcon, shouldAnimate, slotId],
		([path, animating, slot]) => {
			if (!path || !animating) return
			if (gifIconSettings.syncAllGifIcons) {
				resyncGlobalGif(path)
			} else if (slot === ACTIVE_INSTANCE_GIF_SLOT) {
				resyncActiveInstanceGif()
			}
		},
		{ immediate: true, flush: 'post' },
	)
}
