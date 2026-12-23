import { reactive, watch } from 'vue'

const STORAGE_KEY = 'modrinth:custom-gif-icon-settings'

export interface GifIconSettings {
	enableAnimatedGifIcons: boolean
	sidebarAnimateOnlySelected: boolean
	sidebarAnimateOnHover: boolean
	libraryAnimateOnlyOnHover: boolean
}

const DEFAULT_SETTINGS: GifIconSettings = {
	enableAnimatedGifIcons: true,
	sidebarAnimateOnlySelected: true,
	sidebarAnimateOnHover: true,
	libraryAnimateOnlyOnHover: true,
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
		}
	} catch {
		return { ...DEFAULT_SETTINGS }
	}
}

const gifIconSettings = reactive<GifIconSettings>(loadSettings())

watch(
	() =>
		[
			gifIconSettings.enableAnimatedGifIcons,
			gifIconSettings.sidebarAnimateOnlySelected,
			gifIconSettings.sidebarAnimateOnHover,
			gifIconSettings.libraryAnimateOnlyOnHover,
		] as const,
	([
		enableAnimatedGifIcons,
		sidebarAnimateOnlySelected,
		sidebarAnimateOnHover,
		libraryAnimateOnlyOnHover,
	]) => {
		try {
			window.localStorage.setItem(
				STORAGE_KEY,
				JSON.stringify({
					enableAnimatedGifIcons,
					sidebarAnimateOnlySelected,
					sidebarAnimateOnHover,
					libraryAnimateOnlyOnHover,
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
