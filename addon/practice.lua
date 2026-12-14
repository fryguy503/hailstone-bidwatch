-- The walkthrough owns a throwaway auction. It has no connection to a
-- character session, chat queue, saved awards or the host clock.
local E=require('engine')
local Practice={}
Practice.__index=Practice

function Practice.new()
    local db=E.new()
    db.rules.announce=false
    return setmetatable({step=1,item='Crown of Starlight',db=db},Practice)
end

function Practice:advance()
    local db=self.db
    if self.step==1 then
        local lot,err=E.open(db,self.item,0)
        if not lot then return nil,err end
        local mira,why=E.bid(db,lot.id,{sender='Mira',channel='raid',amount=35,tag='Main'},5)
        if not mira then return nil,why end
        local kestrel,reason=E.bid(db,lot.id,{sender='Kestrel',channel='raid',amount=50,tag='MT'},15)
        if not kestrel then return nil,reason end
        self.lot=lot
    elseif self.step==2 then
        local closed,err=E.close(db,self.lot.id,self.lot.deadline)
        if not closed then return nil,err end
    elseif self.step==3 then
        local award,err=E.award(db,self.lot.id,self.lot.closed+2)
        if not award then return nil,err end
    else
        return nil,'Practice already complete'
    end
    self.step=self.step+1
    return true
end

function Practice:verify(accepted)
    if self.step~=3 or E.pending(self.db,self.lot.id)==0 then
        return nil,'No practice bid awaiting review'
    end
    local row,err=E.verify(self.db,self.lot.id,'Kestrel',accepted,self.lot.closed+1)
    if not row then return nil,err end
    return true
end

function Practice:back()
    if self.step==1 then return nil,'Already at the first step' end
    -- Replay the sample instead of undoing a decision on a closed auction.
    local previous=Practice.new()
    while previous.step<self.step-1 do
        local ok,err=previous:advance()
        if not ok then return nil,err end
    end
    self.step,self.db,self.lot=previous.step,previous.db,previous.lot
    return true
end

return Practice
