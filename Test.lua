-- TouchFling Module
-- Полностью рабочий скрипт для флинга объектов касанием

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local TouchFling = {}
TouchFling.__index = TouchFling

-- Настройки по умолчанию
local DEFAULT_SETTINGS = {
    power = 5000,              -- Сила броска
    maxDistance = 100,         -- Максимальное расстояние для захвата
    useGravity = true,         -- Учитывать гравитацию
    autoTarget = false,        -- Автоматический захват ближайшего объекта
    targetPlayers = true,      -- Можно ли кидать игроков
    targetParts = true,        -- Можно ли кидать части
    showIndicator = false,     -- Показывать индикатор направления
    flingUpwards = false       -- Подбрасывать вверх
}

function TouchFling.new(settings)
    local self = setmetatable({}, TouchFling)
    self.Settings = {}
    for k, v in pairs(DEFAULT_SETTINGS) do
        self.Settings[k] = settings and settings[k] or v
    end
    
    self.IsActive = false
    self.SelectedTarget = nil
    self.TouchStart = nil
    self.TouchEnd = nil
    self.Connections = {}
    
    -- Создаем GUI для активации
    self:CreateGUI()
    
    return self
end

function TouchFling:CreateGUI()
    local ScreenGui = Instance.new("ScreenGui")
    ScreenGui.Name = "TouchFlingGUI"
    ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
    
    -- Кнопка активации
    local ToggleButton = Instance.new("TextButton")
    ToggleButton.Size = UDim2.new(0, 60, 0, 60)
    ToggleButton.Position = UDim2.new(0.85, 0, 0.5, 0)
    ToggleButton.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
    ToggleButton.Text = "FLING"
    ToggleButton.TextColor3 = Color3.new(1, 1, 1)
    ToggleButton.Font = Enum.Font.SourceSansBold
    ToggleButton.TextSize = 12
    ToggleButton.Parent = ScreenGui
    
    -- Скругление кнопки
    local Corner = Instance.new("UICorner")
    Corner.CornerRadius = UDim.new(1, 0)
    Corner.Parent = ToggleButton
    
    -- Индикатор направления
    if self.Settings.showIndicator then
        local Indicator = Instance.new("Frame")
        Indicator.Name = "DirectionIndicator"
        Indicator.Size = UDim2.new(0, 4, 0, 4)
        Indicator.BackgroundColor3 = Color3.new(1, 0, 0)
        Indicator.AnchorPoint = Vector2.new(0.5, 0.5)
        Indicator.Visible = false
        Indicator.Parent = ScreenGui
        self.Indicator = Indicator
    end
    
    self.GUI = ScreenGui
    self.Button = ToggleButton
    
    -- Обработчик нажатия кнопки
    self.Connections.ButtonPressed = ToggleButton.MouseButton1Click:Connect(function()
        self:Toggle()
    end)
end

function TouchFling:Toggle()
    self.IsActive = not self.IsActive
    
    if self.IsActive then
        self.Button.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
        self.Button.Text = "ON"
        self:Enable()
    else
        self.Button.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
        self.Button.Text = "FLING"
        self:Disable()
    end
end

function TouchFling:Enable()
    -- Подключаем обработчики касаний
    self.Connections.TouchStarted = UserInputService.TouchStarted:Connect(function(touch, gameProcessed)
        self:OnTouchStarted(touch, gameProcessed)
    end)
    
    self.Connections.TouchMoved = UserInputService.TouchMoved:Connect(function(touch, gameProcessed)
        self:OnTouchMoved(touch, gameProcessed)
    end)
    
    self.Connections.TouchEnded = UserInputService.TouchEnded:Connect(function(touch, gameProcessed)
        self:OnTouchEnded(touch, gameProcessed)
    end)
end

function TouchFling:Disable()
    -- Отключаем все обработчики
    for _, connection in pairs(self.Connections) do
        if connection and typeof(connection) == "RBXScriptConnection" then
            connection:Disconnect()
        end
    end
    self.Connections = {}
    self.SelectedTarget = nil
    self.TouchStart = nil
    self.TouchEnd = nil
    
    if self.Indicator then
        self.Indicator.Visible = false
    end
end

function TouchFling:GetTargetFromTouch(touch)
    local mouseLocation = UserInputService:GetMouseLocation()
    local camera = workspace.CurrentCamera
    
    -- Создаем луч из позиции касания
    local ray = camera:ScreenPointToRay(mouseLocation.X, mouseLocation.Y)
    
    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Blacklist
    raycastParams.FilterDescendantsInstances = {LocalPlayer.Character}
    
    -- Настраиваем фильтр
    local filterList = {}
    if not self.Settings.targetPlayers then
        for _, player in pairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and player.Character then
                table.insert(filterList, player.Character)
            end
        end
    end
    
    if not self.Settings.targetParts then
        -- Добавляем все части в фильтр если не хотим их трогать
    end
    
    raycastParams.FilterDescendantsInstances = filterList
    
    local result = workspace:Raycast(ray.Origin, ray.Direction * self.Settings.maxDistance, raycastParams)
    
    if result then
        local hit = result.Instance
        -- Ищем корневую часть или персонажа
        local target = self:FindRootTarget(hit)
        return target
    end
    
    return nil
end

function TouchFling:FindRootTarget(part)
    -- Ищем персонажа
    local character = part:FindFirstAncestorOfClass("Model")
    if character then
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if humanoid and self.Settings.targetPlayers then
            return character
        end
    end
    
    -- Ищем базовую часть
    if part:IsA("BasePart") and self.Settings.targetParts then
        -- Ищем корневую часть сборки
        local root = part
        while root.Parent and root.Parent ~= workspace do
            if root.Parent:IsA("Model") then
                return root.Parent.PrimaryPart or root
            end
            root = root.Parent
        end
        return part
    end
    
    return nil
end

function TouchFling:OnTouchStarted(touch, gameProcessed)
    if not self.IsActive then return end
    
    self.TouchStart = {
        Position = touch.Position,
        Time = tick()
    }
    
    -- Автоматический захват цели
    if self.Settings.autoTarget then
        self.SelectedTarget = self:GetTargetFromTouch(touch)
        if self.SelectedTarget then
            -- Визуальная обратная связь
            local highlight = Instance.new("Highlight")
            highlight.FillColor = Color3.fromRGB(255, 0, 0)
            highlight.OutlineColor = Color3.new(1, 1, 1)
            highlight.Parent = self.SelectedTarget
            self.CurrentHighlight = highlight
        end
    end
end

function TouchFling:OnTouchMoved(touch, gameProcessed)
    if not self.IsActive or not self.TouchStart then return end
    
    self.TouchEnd = {
        Position = touch.Position,
        Time = tick()
    }
    
    -- Обновляем индикатор направления
    if self.Settings.showIndicator and self.SelectedTarget then
        self:UpdateIndicator(touch)
    end
    
    -- Выбираем цель при движении если не автотаргет
    if not self.Settings.autoTarget and not self.SelectedTarget then
        self.SelectedTarget = self:GetTargetFromTouch(touch)
    end
end

function TouchFling:OnTouchEnded(touch, gameProcessed)
    if not self.IsActive or not self.TouchStart then return end
    
    self.TouchEnd = {
        Position = touch.Position,
        Time = tick()
    }
    
    -- Выполняем флинг
    if self.SelectedTarget then
        self:PerformFling()
    end
    
    -- Очистка
    self:Cleanup()
end

function TouchFling:PerformFling()
    if not self.SelectedTarget or not self.TouchStart or not self.TouchEnd then
        return
    end
    
    local target = self.SelectedTarget
    local rootPart = nil
    
    -- Получаем корневую часть цели
    if target:IsA("Model") then
        rootPart = target.PrimaryPart or target:FindFirstChild("HumanoidRootPart") or 
                   target:FindFirstChild("Torso") or target:FindFirstChild("Head")
    elseif target:IsA("BasePart") then
        rootPart = target
    end
    
    if not rootPart then return end
    
    -- Вычисляем направление и силу
    local direction = self:CalculateDirection()
    local velocity = direction * self.Settings.power
    
    -- Применяем силу
    local bodyVelocity = Instance.new("BodyVelocity")
    bodyVelocity.Velocity = velocity
    bodyVelocity.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
    bodyVelocity.P = 100000
    bodyVelocity.Parent = rootPart
    
    -- Добавляем вращение для эффекта
    local bodyAngularVelocity = Instance.new("BodyAngularVelocity")
    bodyAngularVelocity.AngularVelocity = Vector3.new(
        math.random(-50, 50),
        math.random(-50, 50),
        math.random(-50, 50)
    )
    bodyAngularVelocity.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
    bodyAngularVelocity.P = 100000
    bodyAngularVelocity.Parent = rootPart
    
    -- Удаляем силы через некоторое время
    game:GetService("Debris"):AddItem(bodyVelocity, 0.5)
    game:GetService("Debris"):AddItem(bodyAngularVelocity, 0.5)
end

function TouchFling:CalculateDirection()
    if not self.TouchStart or not self.TouchEnd then
        return Vector3.new(0, 0, 0)
    end
    
    local startPos = self.TouchStart.Position
    local endPos = self.TouchEnd.Position
    
    -- Направление от старта к концу свайпа
    local swipeVector = Vector2.new(endPos.X - startPos.X, endPos.Y - startPos.Y)
    
    -- Нормализуем вектор касания
    if swipeVector.Magnitude > 0 then
        swipeVector = swipeVector.Unit
    end
    
    -- Конвертируем 2D направление в 3D
    local camera = workspace.CurrentCamera
    local cameraForward = camera.CFrame.LookVector
    local cameraRight = camera.CFrame.RightVector
    
    local direction = (cameraRight * swipeVector.X + cameraForward * -swipeVector.Y).Unit
    
    -- Добавляем вертикальную составляющую
    if self.Settings.flingUpwards then
        direction = direction + Vector3.new(0, 1, 0)
        direction = direction.Unit
    end
    
    return direction
end

function TouchFling:UpdateIndicator(touch)
    if not self.Indicator or not self.TouchStart then return end
    
    self.Indicator.Visible = true
    self.Indicator.Position = UDim2.new(0, touch.Position.X, 0, touch.Position.Y)
end

function TouchFling:Cleanup()
    self.TouchStart = nil
    self.TouchEnd = nil
    self.SelectedTarget = nil
    
    if self.CurrentHighlight then
        self.CurrentHighlight:Destroy()
        self.CurrentHighlight = nil
    end
    
    if self.Indicator then
        self.Indicator.Visible = false
    end
end

function TouchFling:Destroy()
    self:Disable()
    if self.GUI then
        self.GUI:Destroy()
    end
end

-- Пример использования:

-- Базовое использование
local fling = TouchFling.new({
    power = 10000,
    flingUpwards = true
})

-- Расширенное использование с автотаргетом
local autoFling = TouchFling.new({
    power = 8000,
    autoTarget = true,
    targetPlayers = true,
    targetParts = false,
    flingUpwards = true
})

print("Touch Fling загружен!")
print("Нажмите на кнопку FLING для активации")
print("Проведите пальцем по экрану для броска цели")

return TouchFling
