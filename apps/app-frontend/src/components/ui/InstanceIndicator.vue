<script setup lang="ts">
import { GameIcon, LeftArrowIcon } from '@modrinth/assets'
import { Avatar, ButtonLink, defineMessages, FormattedTag, useVIntl } from '@modrinth/ui'
import { computed } from 'vue'

import {
	ACTIVE_INSTANCE_GIF_SLOT,
	useCanAnimateGifIcons,
	useGifAnimationSync,
	useGifIconSettings,
	withGifSlot,
} from '@/composables/use-gif-icon-settings'
import { useImageThumbnail } from '@/composables/use-image-thumbnail'
import { getInstanceIconUrl } from '@/helpers/instance'

const { formatMessage } = useVIntl()
const messages = defineMessages({
	backToInstance: {
		id: 'app.instance.navigation.back-to-instance',
		defaultMessage: 'Back to instance',
	},
})

type Instance = {
	game_version: string
	loader: string
	path: string
	install_stage: string
	icon_path?: string
	name: string
}

const props = withDefaults(
	defineProps<{
		instance: Instance
		backTab?: string
	}>(),
	{ backTab: undefined },
)

const gifSettings = useGifIconSettings()
const canAnimateGifIcons = useCanAnimateGifIcons()
const localGifIcon = computed(() => {
	const path = props.instance.icon_path
	return path && !/^https?:/.test(path) && path.toLowerCase().endsWith('.gif') ? path : undefined
})
const staticGifPath = computed(() =>
	localGifIcon.value && (!gifSettings.enableAnimatedGifIcons || gifSettings.pauseWhenUnfocused)
		? localGifIcon.value
		: undefined,
)
const staticGifThumbnail = useImageThumbnail(staticGifPath, 96, '', true)
const iconSrc = computed(() => {
	if (localGifIcon.value) {
		const animatedUrl = withGifSlot(
			getInstanceIconUrl(props.instance.icon_path),
			ACTIVE_INSTANCE_GIF_SLOT,
			localGifIcon.value,
		)
		return canAnimateGifIcons.value ? animatedUrl : (staticGifThumbnail.value ?? animatedUrl)
	}
	return getInstanceIconUrl(props.instance.icon_path)
})

useGifAnimationSync(
	() => localGifIcon.value,
	() => canAnimateGifIcons.value,
	() => ACTIVE_INSTANCE_GIF_SLOT,
)

const instanceLink = computed(() => {
	const base = `/instance/${encodeURIComponent(props.instance.id)}`
	return props.backTab ? `${base}/${props.backTab}` : base
})
</script>

<template>
	<div class="flex justify-between items-center border-0 border-b border-divider pb-4">
		<router-link :to="instanceLink" tabindex="-1" class="flex flex-col gap-4 text-primary">
			<span class="flex items-center gap-2">
				<Avatar
					:src="iconSrc"
					:alt="instance.name"
					size="48px"
					pad-transparent-corners
				/>
				<span class="flex flex-col gap-2">
					<span class="font-extrabold bold text-contrast">
						{{ instance.name }}
					</span>
					<span class="text-secondary flex items-center gap-2 font-semibold">
						<GameIcon class="h-5 w-5 text-secondary" />
						<FormattedTag :tag="instance.loader" enforce-type="loader" />
						{{ instance.game_version }}
					</span>
				</span>
			</span>
		</router-link>
		<ButtonLink :to="instanceLink">
			<LeftArrowIcon /> {{ formatMessage(messages.backToInstance) }}
		</ButtonLink>
	</div>
</template>

<style scoped></style>
