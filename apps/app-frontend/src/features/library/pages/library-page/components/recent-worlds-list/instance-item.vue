<script setup lang="ts">
import {
	MoreVerticalIcon,
	PlayIcon,
	SparklesIcon,
	SpinnerIcon,
	StopCircleIcon,
} from '@modrinth/assets'
import {
	Avatar,
	BulletDivider,
	Button,
	type ButtonMenuOption,
	commonMessages,
	ContextMenu,
	contextMenuEventForElement,
	defineMessages,
	injectNotificationManager,
	SmartClickable,
	TagItem,
	TeleportOverflowMenu,
	useFormatDateTime,
	useRelativeTime,
	useVIntl,
} from '@modrinth/ui'
import { capitalizeString } from '@modrinth/utils/utils'
import type { Dayjs } from 'dayjs'
import { computed, onMounted, ref, useTemplateRef } from 'vue'
import { useRouter } from 'vue-router'

import { useAppEvent } from '@/composables/use-app-event'
import { handleSevereError } from '@/composables/use-error.js'
import {
	createGifSlotId,
	useCanAnimateGifIcons,
	useGifAnimationSync,
	useGifIconSettings,
	withGifSlot,
} from '@/composables/use-gif-icon-settings'
import { useImageThumbnail } from '@/composables/use-image-thumbnail'
import type { InstanceCard } from '@/features/instances/use-instance-actions'
import { useInstanceMenu } from '@/features/instances/use-instance-menu'
import { getInstanceIconUrl, kill, run } from '@/helpers/instance'
import { get_by_instance_id } from '@/helpers/process'
import type { GameInstance } from '@/helpers/types'
import { showInstanceInFolder } from '@/helpers/utils'
import { injectServerInstall } from '@/providers/server-install'

const { handleError } = injectNotificationManager()
const { playServerProject } = injectServerInstall()
const { formatMessage } = useVIntl()
const formatRelativeTime = useRelativeTime()
const formatDateTime = useFormatDateTime({
	timeStyle: 'short',
	dateStyle: 'long',
})

const router = useRouter()
const { getInstanceOptions } = useInstanceMenu()

const emit = defineEmits<{
	(e: 'play' | 'stop'): void
}>()

const props = defineProps<{
	instance: GameInstance
	last_played: Dayjs
	newlyAdded?: boolean
}>()

const messages = defineMessages({
	neverPlayed: {
		id: 'app.home.jump-back-in.never-played',
		defaultMessage: 'Never played',
	},
	lockedTooltip: {
		id: 'app.home.jump-back-in.instance-locked',
		defaultMessage: 'This instance has been locked',
	},
	alreadyOpenTooltip: {
		id: 'app.home.jump-back-in.instance-open',
		defaultMessage: 'Instance is already open',
	},
	moreOptions: {
		id: 'app.home.jump-back-in.more-options',
		defaultMessage: 'More options',
	},
	instanceActions: {
		id: 'app.home.jump-back-in.actions.label',
		defaultMessage: 'Instance actions',
	},
})

const instanceIcon = computed(() => props.instance.icon_path)
const gifSettings = useGifIconSettings()
const canAnimateGifIcons = useCanAnimateGifIcons()
const gifSlotId = createGifSlotId()
const isHovered = ref(false)
const localGifIcon = computed(() => {
	const path = instanceIcon.value
	return path && !/^https?:/.test(path) && path.toLowerCase().endsWith('.gif') ? path : undefined
})
const staticGifPath = computed(() =>
	localGifIcon.value && (!gifSettings.enableAnimatedGifIcons || gifSettings.pauseWhenUnfocused)
		? localGifIcon.value
		: undefined,
)
const staticGifThumbnail = useImageThumbnail(
	staticGifPath,
	96,
	() => props.instance.modified ?? '',
	true,
)
const shouldAnimateGif = computed(
	() => gifSettings.enableAnimatedGifIcons && (canAnimateGifIcons.value || isHovered.value),
)
const instanceIconSrc = computed(() => {
	if (localGifIcon.value) {
		const animatedUrl = withGifSlot(
			getInstanceIconUrl(instanceIcon.value),
			gifSlotId,
			localGifIcon.value,
		)
		return shouldAnimateGif.value ? animatedUrl : (staticGifThumbnail.value ?? animatedUrl)
	}
	return getInstanceIconUrl(instanceIcon.value)
})

useGifAnimationSync(
	() => localGifIcon.value,
	() => shouldAnimateGif.value,
	() => gifSlotId,
)

const loader = computed(() => {
	if (props.instance.loader === 'vanilla') {
		return 'Minecraft'
	} else if (props.instance.loader === 'neoforge') {
		return 'NeoForge'
	} else {
		return capitalizeString(props.instance.loader)
	}
})

const loading = ref(false)
const playing = ref(false)
const installing = computed(() => props.instance.install_stage.includes('installing'))

const play = async (event: MouseEvent | null) => {
	event?.stopPropagation()
	if (playDisabled.value) return
	loading.value = true
	const instance = props.instance
	const serverProjectId =
		instance.link?.type === 'server_project' || instance.link?.type === 'server_project_modpack'
			? (instance.link.project_id ?? instance.link.server_project_id)
			: undefined
	try {
		if (serverProjectId) {
			await playServerProject(serverProjectId)
			const processes = await get_by_instance_id(instance.id)
			if (processes.length > 0) emit('play')
		} else {
			await run(instance.id)
			emit('play')
		}
	} catch (err) {
		handleSevereError(err, { instanceId: instance.id })
	} finally {
		loading.value = false
	}
}

const stop = async (event: MouseEvent | null) => {
	event?.stopPropagation()
	loading.value = true
	await kill(props.instance.id).catch(handleError)
	emit('stop')
	loading.value = false
}

useAppEvent('process', async () => {
	await checkProcess()
})

const checkProcess = async () => {
	const runningProcesses = await get_by_instance_id(props.instance.id).catch(handleError)

	playing.value = runningProcesses.length > 0
}

onMounted(() => {
	checkProcess()
})

const cardOptions = useTemplateRef('cardOptions')
const showStop = computed(() => playing.value && !loading.value)
const playDisabled = computed(
	() => props.instance.launch_blocked || playing.value || loading.value || installing.value,
)

const seeInstance = async () => {
	if (installing.value) return
	await router.push(`/instance/${encodeURIComponent(props.instance.id)}`)
}

const openFolder = async () => {
	await showInstanceInFolder(props.instance.id)
}

const instanceCard = computed(
	(): InstanceCard => ({
		instance: props.instance,
		playing: playing.value,
		play,
		stop,
		seeInstance,
		openFolder,
	}),
)

const overflowOptions = computed((): ButtonMenuOption[] =>
	getInstanceOptions(instanceCard.value, { includePlayStop: false }),
)

const contextMenuOptions = computed((): ButtonMenuOption[] =>
	getInstanceOptions(instanceCard.value),
)

function openContextMenu(event: MouseEvent) {
	cardOptions.value?.open(event, () => contextMenuOptions.value)
}

function handleKeydown(event: KeyboardEvent) {
	if (event.key !== 'Enter' || !event.shiftKey) return
	event.preventDefault()
	event.stopPropagation()
	openContextMenu(contextMenuEventForElement(event.currentTarget as HTMLElement))
}
</script>
<template>
	<div
		@contextmenu.prevent.stop="openContextMenu"
		@keydown.capture="handleKeydown"
		@mouseenter="isHovered = true"
		@mouseleave="isHovered = false"
	>
		<SmartClickable class="[--active-scale:0.99]">
			<template v-if="!installing" #clickable>
				<router-link
					class="no-click-animation"
					:to="`/instance/${encodeURIComponent(instance.id)}`"
				/>
			</template>
			<div
				class="card-surface clickable-card grid grid-cols-[auto_minmax(0,3fr)_minmax(0,4fr)_auto] items-center gap-2 rounded-[20px] smart-clickable:highlight-on-hover transition-[filter] ease-out [--hover-brightness:1.1] min-h-20 p-3"
				:class="{ 'border-dashed bg-surface-2': newlyAdded }"
			>
				<Avatar
					:src="instanceIconSrc"
					:tint-by="instance.id"
					no-shadow
					class="!rounded-[14px]"
					size="56px"
					pad-transparent-corners
				/>
				<div class="flex flex-col col-span-2 justify-center gap-1 h-full">
					<div class="flex items-center gap-1.5">
						<div class="text-contrast truncate text-lg font-semibold">
							{{ instance.name }}
						</div>
						<TagItem
							v-if="newlyAdded"
							class="!border-green !bg-bg-green !px-2 !font-medium !text-green"
						>
							<SparklesIcon aria-hidden="true" />
							{{ formatMessage(commonMessages.newInstanceButton) }}
						</TagItem>
					</div>
					<div class="flex items-center gap-1.5 text-base text-secondary">
						<span class="flex items-center gap-1 truncate text-secondary">
							{{ loader }}
							{{ instance.game_version }}
						</span>
						<BulletDivider class="shrink-0" />
						<div
							v-tooltip="!newlyAdded ? formatDateTime(last_played.toDate()) : null"
							class="w-fit shrink-0"
							:class="{
								'cursor-help smart-clickable:allow-pointer-events': !newlyAdded,
							}"
						>
							<template v-if="newlyAdded">
								{{ formatMessage(messages.neverPlayed) }}
							</template>
							<template v-else-if="last_played">
								{{ formatRelativeTime(last_played.toISOString?.()) }}
							</template>
							<template v-else>{{ formatMessage(messages.neverPlayed) }}</template>
						</div>
					</div>
				</div>
				<div data-no-card-click class="flex gap-1 justify-end smart-clickable:allow-pointer-events">
					<Button v-if="showStop" type="colored" color="red" size="lg" @click="stop">
						<StopCircleIcon aria-hidden="true" />
						{{ formatMessage(commonMessages.stopButton) }}
					</Button>
					<Button
						v-else
						v-tooltip="
							instance.launch_blocked
								? formatMessage(messages.lockedTooltip)
								: playing
									? formatMessage(messages.alreadyOpenTooltip)
									: null
						"
						:disabled="playDisabled"
						type="colored"
						color="green"
						size="lg"
						@click="play"
					>
						<SpinnerIcon v-if="loading || installing" aria-hidden="true" class="animate-spin" />
						<PlayIcon v-else aria-hidden="true" />
						{{
							formatMessage(installing ? commonMessages.installingLabel : commonMessages.playButton)
						}}
					</Button>
					<TeleportOverflowMenu
						type="quiet"
						size="lg"
						:label="formatMessage(messages.moreOptions)"
						:options="overflowOptions"
					>
						<MoreVerticalIcon aria-hidden="true" />
					</TeleportOverflowMenu>
				</div>
			</div>
		</SmartClickable>
		<ContextMenu ref="cardOptions" :label="formatMessage(messages.instanceActions)" />
	</div>
</template>
<style scoped>
.clickable-card:has([data-no-card-click]:hover) {
	--hover-brightness: 1;
}
</style>
