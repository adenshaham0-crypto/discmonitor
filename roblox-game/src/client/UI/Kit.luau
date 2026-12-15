--!strict
-- Kit: the handful of constructors every screen is built from. There are no images and no Studio-made UI;
-- each helper creates instances in code, styled from Theme.
--
-- Responsible for the things that must be the same everywhere: parenting last, scaling for small screens,
-- touch targets of at least 44 px after scaling, a press response on every button (never hover-only), one
-- modal open at a time, and sounds that are the built-in rbxasset ones or nothing. Callers give every button
-- and panel a stable Name, because tests and the headless runtime find them by name.
--
-- SKELETON: signatures are the contract (Architecture, section 5); bodies are not written yet.

local Kit = {}

export type PanelProps = {
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	parent: Instance?,
	color: Color3?,
}

export type LabelProps = {
	text: string,
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	parent: Instance?,
	textSize: number?,
	bold: boolean?,
	color: Color3?,
	align: Enum.TextXAlignment?,
}

export type ButtonProps = {
	text: string,
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	parent: Instance?,
	color: Color3?,
	textColor: Color3?,
	textSize: number?,
	onActivated: (() -> ())?,
}

export type ProgressBarProps = {
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	parent: Instance?,
	color: Color3?,
}

-- `set` takes a fraction 0..1; `tween` animates the change.
export type ProgressBar = { root: Frame, set: (fraction: number, tween: boolean?) -> () }

export type ModalProps = { name: string, title: string, size: UDim2? }

-- `root` is the window, `body` the area below the title bar that the caller fills.
export type Modal = {
	root: Frame,
	body: Frame,
	open: () -> (),
	close: () -> (),
	toggle: () -> (),
	isOpen: () -> boolean,
}

export type SoundKind = "click" | "success" | "error" | "coin"

-- Instance.new(className) with `props` assigned and `children` parented to it. Parent is applied last.
function Kit.new(className: string, props: { [string]: any }?, children: { Instance }?): Instance
	error("not implemented: Kit.new")
end

-- A ScreenGui in the local player's PlayerGui with ResetOnSpawn = false and a UIScale that shrinks the layout
-- on small screens.
function Kit.screen(name: string, displayOrder: number?): ScreenGui
	error("not implemented: Kit.screen")
end

function Kit.panel(props: PanelProps): Frame
	error("not implemented: Kit.panel")
end

function Kit.label(props: LabelProps): TextLabel
	error("not implemented: Kit.label")
end

-- Press tween and click sound built in. `onActivated` is connected to Activated, which fires for touch,
-- mouse and gamepad alike.
function Kit.button(props: ButtonProps): TextButton
	error("not implemented: Kit.button")
end

function Kit.progressBar(props: ProgressBarProps): ProgressBar
	error("not implemented: Kit.progressBar")
end

-- Centred window over a dim backdrop, with a title and a close button. Opening one closes any other.
function Kit.modal(props: ModalProps): Modal
	error("not implemented: Kit.modal")
end

-- Creates and plays the tween, and returns it so the caller can wait for it or cancel it.
function Kit.tween(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
): Tween
	error("not implemented: Kit.tween")
end

-- Built-in rbxasset sounds only. Silently does nothing if the sound is missing.
function Kit.playSound(kind: SoundKind)
	error("not implemented: Kit.playSound")
end

return Kit
