-- PowerPoint export of the reveal.js deck.
-- pandoc puts everything outside a columns block on a slide of its own and
-- drops raw HTML. This filter moves that content into the text columns and
-- rebuilds the access staircase as a list.

if not FORMAT:match("pptx") then
  return {}
end

local function has_image(blocks)
  local found = false
  pandoc.walk_block(pandoc.Div(blocks), {
    Image = function() found = true end
  })
  return found
end

-- staircase: one list item per rung, label in bold
local function staircase(html)
  local items = {}
  local doc = pandoc.read(html, "html")
  doc:walk({
    Div = function(div)
      if div.classes:includes("srung") then
        local inlines = pandoc.utils.blocks_to_inlines(div.content)
        inlines = inlines:walk({
          Span = function(span)
            if span.classes:includes("lbl") then
              local label = span.content
              label:insert(pandoc.Str(":"))
              return pandoc.Strong(label)
            end
          end
        })
        table.insert(items, { pandoc.Plain(inlines) })
      end
    end
  })
  return pandoc.BulletList(items)
end

local function reshape(slide)
  -- raw HTML first
  local blocks = pandoc.List()
  for _, b in ipairs(slide) do
    if b.t == "RawBlock" and b.format == "html" then
      if b.text:match("access%-stair") then
        blocks:insert(staircase(b.text))
      end
    else
      blocks:insert(b)
    end
  end

  local cols_at
  for i, b in ipairs(blocks) do
    if b.t == "Div" and b.classes:includes("columns") then cols_at = i end
  end
  if not cols_at then return blocks end

  local columns = blocks[cols_at]
  local header, before, after, notes = nil, pandoc.List(), pandoc.List(), pandoc.List()
  for i, b in ipairs(blocks) do
    if b.t == "Header" and i == 1 then
      header = b
    elseif b.t == "Div" and b.classes:includes("notes") then
      notes:insert(b)
    elseif i < cols_at then
      before:insert(b)
    elseif i > cols_at then
      after:insert(b)
    end
  end

  -- photo credits leave the image column
  local first_text, last_text
  for _, col in ipairs(columns.content) do
    if col.t == "Div" and col.classes:includes("column") then
      if has_image(col.content) then
        local keep = pandoc.List()
        for _, b in ipairs(col.content) do
          if b.t == "Div" and b.classes:includes("img-credit") then
            b = b:walk({ Para = function(p)
              return pandoc.Para({ pandoc.Emph(p.content) })
            end })
            after:insert(b)
          else
            keep:insert(b)
          end
        end
        col.content = keep
      else
        first_text = first_text or col
        last_text = col
      end
    end
  end
  if not first_text then return blocks end

  for i = #before, 1, -1 do first_text.content:insert(1, before[i]) end
  for _, b in ipairs(after) do last_text.content:insert(b) end

  local out = pandoc.List()
  if header then out:insert(header) end
  out:insert(columns)
  out:extend(notes)
  return out
end

function Pandoc(doc)
  local out, slide = pandoc.List(), pandoc.List()
  local function flush()
    if #slide > 0 then out:extend(reshape(slide)) end
    slide = pandoc.List()
  end
  for _, b in ipairs(doc.blocks) do
    if b.t == "Header" and b.level <= 2 then flush() end
    slide:insert(b)
  end
  flush()
  doc.blocks = out
  return doc
end
