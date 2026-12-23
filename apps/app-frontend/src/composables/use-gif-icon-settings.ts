import { reactive, watch } from 'vue'

const STORAGE_KEY = 'modrinth:custom-gif-icon-settings'

export interface GifIconSettings {
	sidebarAnimateOnlySelected: boolean
	libraryAnimateOnlyOnHover: boolean
}

const DEFAULT_SETTINGS: GifIconSettings = {
	sidebarAnimateOnlySelected: true,
	libraryAnimateOnlyOnHover: true,
}

function loadSettings(): GifIconSettings {
	try {
		const raw = window.localStorage.getItem(STORAGE_KEY)
		if (!raw) return { ...DEFAULT_SETTINGS }
		const parsed = JSON.parse(raw) as Partial<GifIconSettings>
		return {
			sidebarAnimateOnlySelected:
				typeof parsed.sidebarAnimateOnlySelected === 'boolean'
					? parsed.sidebarAnimateOnlySelected
					: DEFAULT_SETTINGS.sidebarAnimateOnlySelected,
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
	() => [
		gifIconSettings.sidebarAnimateOnlySelected,
		gifIconSettings.libraryAnimateOnlyOnHover,
	] as const,
	([sidebarAnimateOnlySelected, libraryAnimateOnlyOnHover]) => {
		try {
			window.localStorage.setItem(
				STORAGE_KEY,
				JSON.stringify({ sidebarAnimateOnlySelected, libraryAnimateOnlyOnHover }),
			)
		} catch {
			// Ignore storage errors (e.g. private mode or quota limits)
		}
	},
)

export function useGifIconSettings() {
	return gifIconSettings
}
