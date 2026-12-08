--[[
	PAINEL DE MOVIMENTO - LocalScript (roda no CLIENTE)

	Funcionalidades:
	  1. Pulo infinito
	  2. Voar
	  3. Noclip
	  4. Godmode (limitado, veja abaixo)
	  5. Velocidade
	  6. Fullbright
	  7. Andar na água (limitado, veja abaixo)

	LIMITAÇÕES (importante):
	  - Tudo roda no cliente. O servidor é a autoridade do jogo: se ele
	    validar posição, velocidade ou vida, o efeito pode ser revertido
	    ou o jogador pode ser kickado por anticheat.
	  - local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local Lighting         = game:GetService("Lighting")
local Workspace        = game:GetService("Workspace")

local player = Players.LocalPlayer
if not player then
	warn("Este script precisa rodar no cliente (LocalScript).")
	return
end

--------------------------------------------------------------------------
-- CONFIGURAÇÃO
--------------------------------------------------------------------------
local CONFIG = {
	FlySpeed     = 60,   -- velocidade do voo (studs/s)
	SpeedDefault = 50,   -- velocidade inicial do recurso "Velocidade"
	SpeedMin     = 16,
	SpeedMax     = 200,
	SpeedStep    = 8,
	WaterRayDown = 40,   -- alcance do raycast para baixo ao procurar água
}

-- Cores do tema
local C = {
	Background = Color3.fromRGB(22, 24, 31),
	Header     = Color3.fromRGB(30, 33, 43),
	Row        = Color3.fromRGB(34, 37, 48),
	Accent     = Color3.fromRGB(88, 130, 255),
	Off        = Color3.fromRGB(70, 74, 90),
	Text       = Color3.fromRGB(235, 238, 245),
	Muted      = Color3.fromRGB(150, 156, 175),
	White      = Color3.fromRGB(255, 255, 255),
	Danger     = Color3.fromRGB(235, 87, 87),
}

--------------------------------------------------------------------------
-- ESTADO
--------------------------------------------------------------------------
local state = {
	InfiniteJump = false,
	Fly          = false,
	Noclip       = false,
	Godmode      = false,
	Speed        = false,
	Fullbright   = false,
	WaterWalk    = false,
}

local walkSpeedValue = CONFIG.SpeedDefault
local connections = {}   -- todas as conexões, para desconectar ao fechar
local cleaned = false

local function track(conn)
	table.insert(connections, conn)
	return conn
end

--------------------------------------------------------------------------
-- HELPERS
--------------------------------------------------------------------------
local function getHumanoid()
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function getRoot()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- Cria uma instância já com propriedades; o Parent é definido por último
local function new(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

--------------------------------------------------------------------------
-- 1. PULO INFINITO
--------------------------------------------------------------------------
track(UserInputService.JumpRequest:Connect(function()
	if not state.InfiniteJump then return end
	local hum = getHumanoid()
	if hum then
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
end))

--------------------------------------------------------------------------
-- 2. VOAR
--------------------------------------------------------------------------
local flyBV, flyBG
local flyUp, flyDown = false, false

local function stopFly()
	if flyBV then flyBV:Destroy() flyBV = nil end
	if flyBG then flyBG:Destroy() flyBG = nil end
	local hum = getHumanoid()
	if hum then hum.AutoRotate = true end
end

local function flyTick()
	local root, hum, cam = getRoot(), getHumanoid(), Workspace.CurrentCamera
	if not (root and hum and cam) then return end

	-- Cria (ou recria após respawn) os movers
	if not flyBV or flyBV.Parent ~= root then
		if flyBV then flyBV:Destroy() end
		flyBV = new("BodyVelocity", {
			MaxForce = Vector3.new(9e9, 9e9, 9e9),
			Velocity = Vector3.new(0, 0, 0),
		}, root)
	end
	if not flyBG or flyBG.Parent ~= root then
		if flyBG then flyBG:Destroy() end
		flyBG = new("BodyGyro", {
			MaxTorque = Vector3.new(9e9, 9e9, 9e9),
			P = 20000,
			CFrame = cam.CFrame,
		}, root)
	end

	hum.AutoRotate = false

	-- Converte a direção do analógico para o espaço da câmera,
	-- assim "para frente" voa na direção em que a câmera olha (inclui inclinação)
	local camCF = cam.CFrame
	local move = camCF:VectorToObjectSpace(hum.MoveDirection)
	local dir = camCF.RightVector * move.X + camCF.LookVector * (-move.Z)

	-- Subir / descer (botões na tela ou teclado)
	if flyUp or UserInputService:IsKeyDown(Enum.KeyCode.Space) then
		dir = dir + Vector3.new(0, 1, 0)
	end
	if flyDown or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
		dir = dir - Vector3.new(0, 1, 0)
	end

	if dir.Magnitude > 1 then
		dir = dir.Unit
	end

	flyBV.Velocity = dir * CONFIG.FlySpeed
	flyBG.CFrame = camCF
end

--------------------------------------------------------------------------
-- 3. NOCLIP
--------------------------------------------------------------------------
local noclipChanged = {}  -- partes que este script desativou

local function restoreNoclip()
	for part in pairs(noclipChanged) do
		if part.Parent then
			part.CanCollide = true
		end
	end
	noclipChanged = {}
end

track(RunService.Stepped:Connect(function()
	if not state.Noclip then return end
	local char = player.Character
	if not char then return end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") and d.CanCollide then
			d.CanCollide = false
			noclipChanged[d] = true
		end
	end
end))

--------------------------------------------------------------------------
-- 4. GODMODE (limitado: a vida real é do servidor)
--------------------------------------------------------------------------
local godApplied = setmetatable({}, { __mode = "k" })  -- humanoids já configurados

local function godTick()
	local hum = getHumanoid()
	if not hum then return end

	if not godApplied[hum] then
		godApplied[hum] = true
		pcall(function()
			hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
		end)
	end

	if hum.Health > 0 and hum.Health < hum.MaxHealth then
		hum.Health = hum.MaxHealth
	end
end

local function godRestore()
	local hum = getHumanoid()
	if hum then
		godApplied[hum] = nil
		pcall(function()
			hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
		end)
	end
end

--------------------------------------------------------------------------
-- 5. VELOCIDADE
--------------------------------------------------------------------------
local originalWalkSpeed = 16

local function speedTick()
	local hum = getHumanoid()
	if hum and hum.WalkSpeed ~= walkSpeedValue then
		hum.WalkSpeed = walkSpeedValue
	end
end

--------------------------------------------------------------------------
-- 6. FULLBRIGHT
--------------------------------------------------------------------------
local fullbrightTarget = {
	Brightness     = 2,
	ClockTime      = 14,
	FogEnd         = 100000,
	GlobalShadows  = false,
	Ambient        = Color3.fromRGB(178, 178, 178),
	OutdoorAmbient = Color3.fromRGB(178, 178, 178),
}
local lightingOriginal = nil

local function fullbrightApply()
	for prop, value in pairs(fullbrightTarget) do
		if Lighting[prop] ~= value then
			Lighting[prop] = value
		end
	end
end

local function fullbrightEnable()
	lightingOriginal = {}
	for prop in pairs(fullbrightTarget) do
		lightingOriginal[prop] = Lighting[prop]
	end
	fullbrightApply()
end

local function fullbrightDisable()
	if lightingOriginal then
		for prop, value in pairs(lightingOriginal) do
			Lighting[prop] = value
		end
		lightingOriginal = nil
	end
end

--------------------------------------------------------------------------
-- 7. ANDAR NA ÁGUA (somente água de Terrain)
--------------------------------------------------------------------------
local waterPlatform = nil
local waterParams = RaycastParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Exclude
waterParams.IgnoreWater = false  -- faz o raycast "enxergar" a água do Terrain

local function destroyWaterPlatform()
	if waterPlatform then
		waterPlatform:Destroy()
		waterPlatform = nil
	end
end

local function waterTick()
	local root, char = getRoot(), player.Character
	if not (root and char) then return end

	if not waterPlatform then
		waterPlatform = new("Part", {
			Name = "PlataformaAgua",
			Anchored = true,
			CanCollide = true,
			CanTouch = false,
			Transparency = 1,
			CastShadow = false,
			Size = Vector3.new(12, 1, 12),
		})
	end

	waterParams.FilterDescendantsInstances = { char, waterPlatform }

	-- Raycast de cima para baixo a partir do personagem
	local origin = root.Position + Vector3.new(0, 3, 0)
	local result = Workspace:Raycast(origin, Vector3.new(0, -CONFIG.WaterRayDown, 0), waterParams)

	if result and result.Material == Enum.Material.Water then
		waterPlatform.CFrame = CFrame.new(root.Position.X, result.Position.Y - 0.5, root.Position.Z)
		waterPlatform.Parent = Workspace
	else
		waterPlatform.Parent = nil
	end
end

--------------------------------------------------------------------------
-- GUI
--------------------------------------------------------------------------
local playerGui = player:WaitForChild("PlayerGui")

-- Remove uma instância anterior (a antiga se limpa sozinha no próximo frame)
local old = playerGui:FindFirstChild("PainelMovimento")
if old then old:Destroy() end

local viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(800, 600)
local HEADER_H = 38
local PANEL_W  = math.floor(math.clamp(viewport.X - 24, 200, 260))
local BODY_H   = math.floor(math.clamp(viewport.Y - 110, 120, 310))

local gui = new("ScreenGui", {
	Name = "PainelMovimento",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 100,
}, playerGui)

-- Janela principal
local main = new("Frame", {
	Name = "Janela",
	Size = UDim2.fromOffset(PANEL_W, HEADER_H + BODY_H),
	Position = UDim2.new(0.5, -math.floor(PANEL_W / 2), 0.5, -math.floor((HEADER_H + BODY_H) / 2)),
	BackgroundColor3 = C.Background,
	BorderSizePixel = 0,
	ClipsDescendants = true,
}, gui)
new("UICorner", { CornerRadius = UDim.new(0, 12) }, main)
new("UIStroke", { Color = Color3.fromRGB(55, 60, 78), Thickness = 1 }, main)

-- Cabeçalho (área de arrastar)
local header = new("Frame", {
	Name = "Cabecalho",
	Size = UDim2.new(1, 0, 0, HEADER_H),
	BackgroundColor3 = C.Header,
	BorderSizePixel = 0,
}, main)

new("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.new(0, 14, 0, 0),
	Size = UDim2.new(1, -90, 1, 0),
	Font = Enum.Font.GothamBold,
	Text = "Controles",
	TextColor3 = C.Text,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Left,
}, header)

local function headerButton(text, xOffset, color)
	return new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, xOffset, 0.5, 0),
		Size = UDim2.fromOffset(30, 28),
		BackgroundColor3 = color,
		Font = Enum.Font.GothamBold,
		Text = text,
		TextColor3 = C.White,
		TextSize = 16,
		AutoButtonColor = true,
	}, header)
end

local minBtn   = headerButton("−", -44, C.Off)
local closeBtn = headerButton("×", -8, C.Danger)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, minBtn)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, closeBtn)

-- Corpo com rolagem (útil em telas pequenas)
local body = new("ScrollingFrame", {
	Name = "Corpo",
	Position = UDim2.new(0, 0, 0, HEADER_H),
	Size = UDim2.new(1, 0, 0, BODY_H),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = C.Muted,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
}, main)
new("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, body)
new("UIPadding", {
	PaddingTop = UDim.new(0, 8),
	PaddingBottom = UDim.new(0, 8),
	PaddingLeft = UDim.new(0, 8),
	PaddingRight = UDim.new(0, 8),
}, body)

--------------------------------------------------------------------------
-- Arrastar a janela (mouse e toque)
--------------------------------------------------------------------------
do
	local dragging = false
	local dragStart, startPos

	track(header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = main.Position
			local c
			c = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
					c:Disconnect()
				end
			end)
		end
	end))

	track(UserInputService.InputChanged:Connect(function(input)
		if not dragging then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			local delta = input.Position - dragStart
			main.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end))
end

--------------------------------------------------------------------------
-- Botões ▲ / ▼ do voo (aparecem só com o Voar ligado)
--------------------------------------------------------------------------
local flyPad = new("Frame", {
	Name = "BotoesVoo",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -16, 0.5, 0),
	Size = UDim2.fromOffset(56, 120),
	BackgroundTransparency = 1,
	Visible = false,
}, gui)

local function holdButton(text, yPos, setter)
	local b = new("TextButton", {
		Position = UDim2.new(0, 0, 0, yPos),
		Size = UDim2.fromOffset(56, 56),
		BackgroundColor3 = C.Background,
		BackgroundTransparency = 0.15,
		Font = Enum.Font.GothamBold,
		Text = text,
		TextColor3 = C.Text,
		TextSize = 22,
		AutoButtonColor = true,
	}, flyPad)
	new("UICorner", { CornerRadius = UDim.new(0, 28) }, b)
	new("UIStroke", { Color = C.Accent, Thickness = 2 }, b)

	track(b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			setter(true)
			local c
			c = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					setter(false)
					c:Disconnect()
				end
			end)
		end
	end))
end

holdButton("▲", 0,  function(v) flyUp = v end)
holdButton("▼", 64, function(v) flyDown = v end)

--------------------------------------------------------------------------
-- Ações ao ligar/desligar cada recurso
--------------------------------------------------------------------------
local handlers = {}

handlers.InfiniteJump = function(_on) end  -- tratado no evento JumpRequest

handlers.Fly = function(on)
	flyUp, flyDown = false, false
	flyPad.Visible = on
	if not on then stopFly() end
end

handlers.Noclip = function(on)
	if not on then restoreNoclip() end
end

handlers.Godmode = function(on)
	if not on then godRestore() end
end

handlers.Speed = function(on)
	local hum = getHumanoid()
	if on then
		if hum then originalWalkSpeed = hum.WalkSpeed end
	else
		if hum then hum.WalkSpeed = originalWalkSpeed end
	end
end

handlers.Fullbright = function(on)
	if on then fullbrightEnable() else fullbrightDisable() end
end

handlers.WaterWalk = function(on)
	if not on then destroyWaterPlatform() end
end

--------------------------------------------------------------------------
-- Linhas com switch ON/OFF
--------------------------------------------------------------------------
local switchRenderers = {}
local rowCount = 0

local function setFeature(key, on)
	state[key] = on
	if switchRenderers[key] then switchRenderers[key](on) end
	handlers[key](on)
end

local function createSwitchRow(labelText, key)
	rowCount = rowCount + 1
	local row = new("Frame", {
		Size = UDim2.new(1, -6, 0, 40),
		BackgroundColor3 = C.Row,
		BorderSizePixel = 0,
		LayoutOrder = rowCount,
	}, body)
	new("UICorner", { CornerRadius = UDim.new(0, 8) }, row)

	new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 12, 0, 0),
		Size = UDim2.new(1, -70, 1, 0),
		Font = Enum.Font.GothamMedium,
		Text = labelText,
		TextColor3 = C.Text,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)

	local sw = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(46, 24),
		BackgroundColor3 = C.Off,
		Text = "",
		AutoButtonColor = false,
	}, row)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, sw)

	local knob = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = C.White,
		BorderSizePixel = 0,
	}, sw)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

	local info = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	switchRenderers[key] = function(on)
		TweenService:Create(sw, info, {
			BackgroundColor3 = on and C.Accent or C.Off,
		}):Play()
		TweenService:Create(knob, info, {
			Position = on and UDim2.new(1, -21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
		}):Play()
	end

	track(sw.Activated:Connect(function()
		setFeature(key, not state[key])
	end))
end

createSwitchRow("Pulo infinito", "InfiniteJump")
createSwitchRow("Voar", "Fly")
createSwitchRow("Noclip", "Noclip")
createSwitchRow("Godmode", "Godmode")
createSwitchRow("Velocidade", "Speed")

-- Linha extra: ajuste do valor da velocidade (− / +)
do
	rowCount = rowCount + 1
	local row = new("Frame", {
		Size = UDim2.new(1, -6, 0, 40),
		BackgroundColor3 = C.Row,
		BorderSizePixel = 0,
		LayoutOrder = rowCount,
	}, body)
	new("UICorner", { CornerRadius = UDim.new(0, 8) }, row)

	local valueLabel = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 56, 0, 0),
		Size = UDim2.new(1, -112, 1, 0),
		Font = Enum.Font.Gotham,
		Text = "Valor: " .. walkSpeedValue,
		TextColor3 = C.Muted,
		TextSize = 14,
	}, row)

	local function stepButton(text, anchorX, xOffset, delta)
		local b = new("TextButton", {
			AnchorPoint = Vector2.new(anchorX, 0.5),
			Position = UDim2.new(anchorX, xOffset, 0.5, 0),
			Size = UDim2.fromOffset(40, 28),
			BackgroundColor3 = C.Off,
			Font = Enum.Font.GothamBold,
			Text = text,
			TextColor3 = C.White,
			TextSize = 18,
			AutoButtonColor = true,
		}, row)
		new("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
		track(b.Activated:Connect(function()
			walkSpeedValue = math.clamp(walkSpeedValue + delta, CONFIG.SpeedMin, CONFIG.SpeedMax)
			valueLabel.Text = "Valor: " .. walkSpeedValue
		end))
	end

	stepButton("−", 0, 8, -CONFIG.SpeedStep)
	stepButton("+", 1, -8, CONFIG.SpeedStep)
end

createSwitchRow("Fullbright", "Fullbright")
createSwitchRow("Andar na água", "WaterWalk")

--------------------------------------------------------------------------
-- Minimizar e fechar
--------------------------------------------------------------------------
local minimized = false
track(minBtn.Activated:Connect(function()
	minimized = not minimized
	body.Visible = not minimized
	minBtn.Text = minimized and "+" or "−"
	main.Size = minimized
		and UDim2.fromOffset(PANEL_W, HEADER_H)
		or UDim2.fromOffset(PANEL_W, HEADER_H + BODY_H)
end))

-- Desliga tudo, restaura o que foi alterado e remove a GUI
local function cleanup()
	if cleaned then return end
	cleaned = true

	for key in pairs(state) do
		state[key] = false
		pcall(handlers[key], false)
	end
	stopFly()
	restoreNoclip()
	destroyWaterPlatform()

	for _, c in ipairs(connections) do
		c:Disconnect()
	end
	connections = {}

	if gui then gui:Destroy() end
end

track(closeBtn.Activated:Connect(cleanup))

--------------------------------------------------------------------------
-- LOOPS PRINCIPAIS
--------------------------------------------------------------------------
-- Voo roda junto com a câmera para ficar suave
track(RunService.RenderStepped:Connect(function()
	if state.Fly then flyTick() end
end))

track(RunService.Heartbeat:Connect(function()
	-- Se a GUI foi destruída por fora (ex.: nova execução), limpa tudo
	if not gui.Parent then
		cleanup()
		return
	end

	if state.Speed      then speedTick() end
	if state.Godmode    then godTick() end
	if state.Fullbright then fullbrightApply() end
	if state.WaterWalk  then waterTick() end
end))Pulo infinito: usa JumpRequest + Humanoid:ChangeState(Jumping).
	    Funciona com o botão de pulo do celular. Jogos com personagem
	    customizado (sem Humanoid) não são suportados.
	  - Voar: usa BodyVelocity + BodyGyro (obsoletos, mas ainda funcionam).
	    Direção vem do analógico + câmera; botões ▲/▼ controlam a altura.
	    No PC: Espaço sobe, Ctrl esquerdo desce.
	  - Noclip: desliga CanCollide das partes do personagem a cada frame.
	    Não atravessa o chão se o jogo te prender por script, e o servidor
	    pode te puxar de volta se detectar posição inválida.
	  - Godmode: a vida é controlada pelo servidor. O script só restaura
	    Health localmente e desativa o estado "Dead" no cliente. Só tem
	    efeito em jogos onde o dano é calculado no cliente. Na maioria dos
	    jogos NÃO impede a morte real.
	  - Velocidade: altera Humanoid.WalkSpeed. Jogos que controlam a
	    velocidade por servidor ou anticheat podem resetar ou punir.
	  - Fullbright: altera propriedades de Lighting. Jogos que mudam a
	    iluminação por script podem sobrescrever; o painel reaplica a cada
	    frame, mas isso pode causar briga com o jogo.
	  - Andar na água: só funciona com água de Terrain (detectada por
	    raycast). Cria uma plataforma invisível local sob os pés, na altura
	    da superfície. Se a "água" do jogo for uma Part comum, ela já é
	    sólida e este recurso não é necessário. Se você estiver
	    totalmente submerso, a plataforma não é criada.
]]

--------------------------------------------------------------------------
-- SERVIÇOS
--------------------------------------------------------------------------

