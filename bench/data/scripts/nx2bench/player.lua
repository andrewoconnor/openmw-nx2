local core = require('openmw.core')
local self = require('openmw.self')

local warmup = 10
local duration = 60
local turns = 2

local elapsed = 0
local state = 'warmup'

return {
    engineHandlers = {
        onFrame = function(dt)
            if dt <= 0 then
                return
            end
            elapsed = elapsed + dt
            if state == 'warmup' then
                self.controls.yawChange = 0
                self.controls.pitchChange = -self.rotation:getPitch()
                if elapsed >= warmup then
                    state = 'turning'
                    elapsed = 0
                    print('nx2bench: start')
                end
            elseif state == 'turning' then
                self.controls.yawChange = turns * 2 * math.pi * dt / duration
                self.controls.pitchChange = 0
                if elapsed >= duration then
                    state = 'done'
                    print('nx2bench: end')
                    core.quit()
                end
            end
        end,
    },
}
