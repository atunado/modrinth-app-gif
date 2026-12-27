<script setup lang="ts">
import {
	AppearanceSettingsLayout,
	injectAuth,
	injectNotificationManager,
	injectUserPreferences,
	provideAppearanceSettings,
	Toggle,
	useVIntl,
} from '@modrinth/ui'
import { useMutation, useQueryClient } from '@tanstack/vue-query'
import { platform } from '@tauri-apps/plugin-os'
import { watchDebounced } from '@vueuse/core'
import { computed, ref } from 'vue'

import { useAppSettings } from '@/composables/use-app-settings.ts'
import { useGifIconSettings } from '@/composables/use-gif-icon-settings'
import { type ColorTheme, type DarkTheme, isDarkTheme, useTheme } from '@/composables/use-theme.ts'
import { type AppSettings, appSettingsKeys, get, set } from '@/helpers/settings.ts'

const theme = useTheme()
const appSettings = useAppSettings()
const gifSettings = useGifIconSettings()
const { locale } = useVIntl()
const isTurkish = computed(() => locale.value.toLowerCase().startsWith('tr'))
const gifLabels = computed(() =>
	isTurkish.value
		? {
				heading: 'Hareketli GIF ikonları',
				masterTitle: 'Hareketli GIF ikonlarını etkinleştir',
				masterDescription:
					'Kapatıldığında tüm GIF ikonları standart Modrinth App gibi ilk karede sabit durur. Dosyalarınız silinmez.',
				pauseUnfocusedTitle: "Uygulama arka plandayken GIF'leri durdur",
				pauseUnfocusedDescription:
					'Modrinth App ön planda değilken (ör. oyun oynarken) GIF ikonlarını ilk karede duraklatır; fare ile üzerine geldiğin ikonlar yine oynar.',
				sidebarTitle: 'Sol menüde yalnızca seçili ikonu oynat',
				sidebarDescription:
					'Sol menüdeki GIF ikonlarını yalnızca şu an seçili olan kurulum için oynatır.',
				sidebarHoverTitle: 'Sol menüde üzerine gelinen ikonu da oynat',
				sidebarHoverDescription:
					'Sol menüde seçili olmasa bile fare ile üzerine geldiğin kurulumun GIF ikonunu oynatır.',
				libraryTitle: 'Kütüphane kartlarında yalnızca üzerine gelince oynat',
				libraryDescription:
					'Kütüphane sayfasındaki GIF ikonlarını yalnızca fare ile üzerine gelindiğinde oynatır.',
				syncAllTitle: 'Aynı GIF ikonlarını tüm alanlarda eşle',
				syncAllDescription:
					'Açıkken aynı GIF dosyasını kullanan tüm kartlar ve menü ikonları senkron oynar (üzerine gelinen kart diğerini baştan başlatabilir). Kapalıyken yalnızca seçili sol menü ikonu ile kurulum başlığı eşlenir.',
			}
		: {
				heading: 'Animated GIF icons',
				masterTitle: 'Enable animated GIF icons',
				masterDescription:
					'Turn off to freeze all GIF icons on their first frame like standard Modrinth App. Your GIF files are kept.',
				pauseUnfocusedTitle: 'Pause GIF icons when app is unfocused',
				pauseUnfocusedDescription:
					'Pause GIF icons on their first frame whenever Modrinth App is not in the foreground; hovering over an icon still plays it.',
				sidebarTitle: 'Only animate selected sidebar icon',
				sidebarDescription:
					'Pause GIF icons in the left sidebar except for the currently selected instance.',
				sidebarHoverTitle: 'Also animate sidebar icon on hover',
				sidebarHoverDescription:
					'Play a sidebar instance GIF icon when you hover over it with your mouse.',
				libraryTitle: 'Only animate library card icons on hover',
				libraryDescription:
					'Pause GIF icons on Library cards until you hover over them with your mouse.',
				syncAllTitle: 'Sync matching GIF icons everywhere',
				syncAllDescription:
					'Keep all instances of the same GIF synchronized across Jump in, Library, and sidebar (hovering a paused copy may restart others). When off, only the selected sidebar icon and instance header stay in sync.',
			},
)
const auth = injectAuth()
const { handleError } = injectNotificationManager()
const { updatePreferences } = injectUserPreferences()
const queryClient = useQueryClient()
const os = platform()

type AppearanceSettingKey =
	| 'theme'
	| 'sync_theme_across_devices'
	| 'advanced_rendering'
	| 'app_zoom'
	| 'native_decorations'

type AppearanceSettings = Pick<AppSettings, AppearanceSettingKey>

function readAppearanceSettings(): AppearanceSettings {
	return {
		theme: theme.preferred,
		sync_theme_across_devices: theme.syncAcrossDevices,
		advanced_rendering: theme.advancedRendering,
		app_zoom: appSettings.appZoom,
		native_decorations: appSettings.nativeDecorations,
	}
}

function applyAppearanceSettings(value: AppearanceSettings, preferredDark?: DarkTheme): void {
	if (preferredDark) {
		theme.preferredDark = preferredDark
	} else if (isDarkTheme(value.theme)) {
		theme.preferredDark = value.theme
	}
	theme.preferred = value.theme
	theme.syncAcrossDevices = value.sync_theme_across_devices
	theme.advancedRendering = value.advanced_rendering
	appSettings.appZoom = value.app_zoom
	appSettings.nativeDecorations = value.native_decorations
}

const settingsMutation = useMutation({
	mutationKey: appSettingsKeys.update,
	scope: { id: 'app-settings' },
	networkMode: 'always',
	mutationFn: async (patch: Partial<AppearanceSettings>) => {
		await set({ ...(await get()), ...patch })
	},
	onMutate: async (patch) => {
		const previousAppearance = readAppearanceSettings()
		const previousPreferredDark = theme.preferredDark
		applyAppearanceSettings({ ...previousAppearance, ...patch })

		await queryClient.cancelQueries({ queryKey: appSettingsKeys.all })
		const previousSettings = queryClient.getQueryData<AppSettings>(appSettingsKeys.all)
		if (previousSettings) {
			queryClient.setQueryData(appSettingsKeys.all, { ...previousSettings, ...patch })
		}

		return { previousAppearance, previousPreferredDark, previousSettings }
	},
	onError: (error, _patch, context) => {
		if (context) {
			applyAppearanceSettings(context.previousAppearance, context.previousPreferredDark)
			if (context.previousSettings) {
				queryClient.setQueryData(appSettingsKeys.all, context.previousSettings)
			}
		}
		handleError(error)
	},
	onSettled: async () => {
		if (queryClient.isMutating({ mutationKey: appSettingsKeys.update }) === 1) {
			await queryClient.invalidateQueries({ queryKey: appSettingsKeys.all })
		}
	},
})

const zoom = ref(appSettings.appZoom)
watchDebounced(zoom, (value) => settingsMutation.mutate({ app_zoom: value }), { debounce: 1000 })

const themeOptions = computed(() =>
	theme.options.filter(
		(option) => option !== 'retro' || appSettings.devMode || theme.preferred === 'retro',
	),
)

const preferredDarkTheme = computed(() => theme.preferredDark)

function setTheme(value: ColorTheme): Promise<void> {
	return settingsMutation.mutateAsync({ theme: value })
}

function setSyncAcrossDevices(enabled: boolean): Promise<void> {
	return settingsMutation.mutateAsync({ sync_theme_across_devices: enabled })
}

function setAdvancedRendering(enabled: boolean): Promise<void> {
	return settingsMutation.mutateAsync({ advanced_rendering: enabled })
}

function setNativeDecorations(enabled: boolean): Promise<void> {
	return settingsMutation.mutateAsync({ native_decorations: enabled })
}

provideAppearanceSettings({
	theme: {
		current: computed(() => theme.preferred),
		options: themeOptions,
		system: computed(() => (theme.native === 'light' ? 'light' : preferredDarkTheme.value)),
		preferredDark: preferredDarkTheme,
		set: setTheme,
		syncAcrossDevices: {
			value: computed(() => theme.syncAcrossDevices),
			set: setSyncAcrossDevices,
		},
		syncDisabled: computed(() => !auth.user.value),
	},
	zoom: {
		value: zoom,
		set: (value) => {
			zoom.value = value
		},
		enabled: computed(() => appSettings.getFeatureFlag('app_zoom')),
	},
	advancedRendering: {
		value: computed(() => theme.advancedRendering),
		set: setAdvancedRendering,
	},
	nativeDecorations:
		os !== 'macos'
			? {
					value: computed(() => appSettings.nativeDecorations),
					set: setNativeDecorations,
				}
			: undefined,
	updatePreferences,
})
</script>

<template>
	<AppearanceSettingsLayout />
	<section class="mt-8 border-0 border-t border-divider pt-6">
		<h2 class="m-0 text-xl font-semibold text-contrast">
			{{ gifLabels.heading }}
		</h2>
		<div class="mt-4 flex flex-col gap-6">
			<div class="flex items-center justify-between gap-4">
				<div>
					<h3 id="gif-enable-master-label" class="m-0 text-lg font-semibold text-contrast">
						{{ gifLabels.masterTitle }}
					</h3>
					<p id="gif-enable-master-description" class="m-0 mt-1">
						{{ gifLabels.masterDescription }}
					</p>
				</div>
				<Toggle
					id="gif-enable-master"
					v-model="gifSettings.enableAnimatedGifIcons"
					aria-labelledby="gif-enable-master-label"
					aria-describedby="gif-enable-master-description"
				/>
			</div>

			<div
				class="flex items-center justify-between gap-4 transition-opacity"
				:class="{ 'opacity-50': !gifSettings.enableAnimatedGifIcons }"
			>
				<div>
					<h3 id="gif-pause-unfocused-label" class="m-0 text-lg font-semibold text-contrast">
						{{ gifLabels.pauseUnfocusedTitle }}
					</h3>
					<p id="gif-pause-unfocused-description" class="m-0 mt-1">
						{{ gifLabels.pauseUnfocusedDescription }}
					</p>
				</div>
				<Toggle
					id="gif-pause-unfocused"
					v-model="gifSettings.pauseWhenUnfocused"
					:disabled="!gifSettings.enableAnimatedGifIcons"
					aria-labelledby="gif-pause-unfocused-label"
					aria-describedby="gif-pause-unfocused-description"
				/>
			</div>

			<div
				class="flex items-center justify-between gap-4 transition-opacity"
				:class="{ 'opacity-50': !gifSettings.enableAnimatedGifIcons }"
			>
				<div>
					<h3 id="gif-sidebar-selected-only-label" class="m-0 text-lg font-semibold text-contrast">
						{{ gifLabels.sidebarTitle }}
					</h3>
					<p id="gif-sidebar-selected-only-description" class="m-0 mt-1">
						{{ gifLabels.sidebarDescription }}
					</p>
				</div>
				<Toggle
					id="gif-sidebar-selected-only"
					v-model="gifSettings.sidebarAnimateOnlySelected"
					:disabled="!gifSettings.enableAnimatedGifIcons"
					aria-labelledby="gif-sidebar-selected-only-label"
					aria-describedby="gif-sidebar-selected-only-description"
				/>
			</div>

			<div
				class="flex items-center justify-between gap-4 transition-opacity"
				:class="{
					'opacity-50':
						!gifSettings.enableAnimatedGifIcons || !gifSettings.sidebarAnimateOnlySelected,
				}"
			>
				<div>
					<h3 id="gif-sidebar-hover-label" class="m-0 text-lg font-semibold text-contrast">
						{{ gifLabels.sidebarHoverTitle }}
					</h3>
					<p id="gif-sidebar-hover-description" class="m-0 mt-1">
						{{ gifLabels.sidebarHoverDescription }}
					</p>
				</div>
				<Toggle
					id="gif-sidebar-hover"
					v-model="gifSettings.sidebarAnimateOnHover"
					:disabled="
						!gifSettings.enableAnimatedGifIcons || !gifSettings.sidebarAnimateOnlySelected
					"
					aria-labelledby="gif-sidebar-hover-label"
					aria-describedby="gif-sidebar-hover-description"
				/>
			</div>

			<div
				class="flex items-center justify-between gap-4 transition-opacity"
				:class="{ 'opacity-50': !gifSettings.enableAnimatedGifIcons }"
			>
				<div>
					<h3 id="gif-library-hover-only-label" class="m-0 text-lg font-semibold text-contrast">
						{{ gifLabels.libraryTitle }}
					</h3>
					<p id="gif-library-hover-only-description" class="m-0 mt-1">
						{{ gifLabels.libraryDescription }}
					</p>
				</div>
				<Toggle
					id="gif-library-hover-only"
					v-model="gifSettings.libraryAnimateOnlyOnHover"
					:disabled="!gifSettings.enableAnimatedGifIcons"
					aria-labelledby="gif-library-hover-only-label"
					aria-describedby="gif-library-hover-only-description"
				/>
			</div>

			<div
				class="flex items-center justify-between gap-4 transition-opacity"
				:class="{ 'opacity-50': !gifSettings.enableAnimatedGifIcons }"
			>
				<div>
					<h3 id="gif-sync-all-label" class="m-0 text-lg font-semibold text-contrast">
						{{ gifLabels.syncAllTitle }}
					</h3>
					<p id="gif-sync-all-description" class="m-0 mt-1">
						{{ gifLabels.syncAllDescription }}
					</p>
				</div>
				<Toggle
					id="gif-sync-all"
					v-model="gifSettings.syncAllGifIcons"
					:disabled="!gifSettings.enableAnimatedGifIcons"
					aria-labelledby="gif-sync-all-label"
					aria-describedby="gif-sync-all-description"
				/>
			</div>
		</div>
	</section>
</template>
