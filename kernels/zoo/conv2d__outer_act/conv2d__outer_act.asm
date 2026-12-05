{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set depthwise = groups == in0_d1 and groups == out0_d1 %}
{% set interleaved = h > 32 and (cout <= 8 or cin == 64) %}
{% set pipelined = h > 16 and cin == 64 and cout == 64 and in0_d2 > 2 and in0_d3 > 2 %}
{% set paired = pipelined and h <= 32 and in0_d3 % 2 == 0 %}
{% set precise = h > 32 and cin <= 64 and not interleaved %}
{% set compact = cin == 128 and cout % 128 == 0 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% if cin <= 64 and cout <= 128 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
{% macro loadtap(tap, slot, addr='LR6') %}
 {% set dy, dx = tap %}
  {{ ['SUB','SET','ADD'][dx+1] }} {{ addr }} {{ ['LR4','LR3','LR5'][dy+1] }}{{ ' CR1' if dx else '' }} ; LD.MULT.CYCLIC {{ addr }} {{ cr.staged if slot == 'LR0' else cr.in0 }} {{ slot }}
{% endmacro %}
{% macro pair(tag, taps, packed=false, preloaded=false, save_output=false) %}
 {% if preloaded %}
 SUB LR8 LR0 CR1{% if interleaved %} ; INC LR7 1{% endif %} ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% elif pipelined and packed %}
 # Set the packed loop bound while loading the duplicated input. Peel
 # channel zero so the input address can become the reduction counter.
 {{ loadtap(taps[0], 'LR0', 'LR8') }} ; SET LR6 {{ cr.v12 }} ;;
 LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11 ; DEC LR6 1 ;;
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; SET LR8 CR0 ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% else %}
 {% if pipelined %}{{ loadtap(taps[0], 'LR0') }} ; SUB LR8 LR0 CR1 ;;
 {% else %}
  {{ loadtap(taps[0], 'LR0') }} ; SET LR8 LR15 ;;
 {% endif %}
  {% if taps|length == 2 %}{{ loadtap(taps[1], 'LR11') }} ;;{% elif packed %}{{ loadtap(taps[0], 'LR11') }} ;;{% endif %}
 {% endif %}
 {% if interleaved %}
  {% if packed and not pipelined %}SET LR6 {{ cr.v12 }} ;; DEC LR6 1 ;;{% endif %}
 {% if cout > 8 %}dot_{{ tag }}:{% endif %}
 {% for c in range(cout if cout <= 8 else (2 if cout % 2 == 0 else 1)) %}
 {% if packed %}
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.weights }}{% if cout > 8 and loop.last %} ; BLT.S LR8 LR6 dot_{{ tag }}{% endif %} ;;
 {% else %}
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }}{% if cout > 8 and loop.last %} ; BLT.S LR8 {{ cr.v12 }} dot_{{ tag }}{% endif %} ;;
 {% endif %}
 {% endfor %}
 {% elif cout <= 32 %}
 {% for c in range(cout) %}
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% endfor %}
 {% else %}
 dot_{{ tag }}:
  MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1{% if save_output %} ; SET LR6 LR3{% endif %} ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 {{ cr.v12 }} dot_{{ tag }} ;;
 {% endif %}
{% endmacro %}
{% macro pixel(y, x) %}
 {% set tag = (y+1) ~ '_' ~ (x+1) %}
 {% set idx = (y+1)*3+x+1 %}
 {% set starts = ['CR0', 'LR9', 'LR10', 'LR13', 'LR14', cr.full ~ '.H', cr.tail ~ '.H', cr.offsets ~ '.L', cr.offsets ~ '.H'] %}
 {% set taps = [] %}
 {% for dy in [-1,0,1] if not y or dy != y %}
 {% for dx in [-1,0,1] if not x or dx != x %}
 {% set unused = taps.append((dy,dx)) %}
 {% endfor %}
 {% endfor %}
 pixel_{{ tag }}:
 {% if pipelined %}
 # Resident bias digits occupy slots 2 and 3. Use their multiply words
 # to fill slots 0 and 1 with the first input pair.
 MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; {{ loadtap(taps[0], 'LR0', 'LR8') }}{% if interleaved %} ; ADD LR6 LR15 LR11{% endif %} ; SET LR7 {{ starts[idx] }} ;;
 {% if interleaved %}MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; {% endif %}{{ loadtap(taps[1], 'LR11', 'LR8') }} ; INC LR7 1 ;;
 {% elif interleaved %}
 SET LR7 {{ starts[idx] }} ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR11 ; SET LR8 CR1 ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR11 ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% else %}
 SET LR7 {{ starts[idx] }} ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR11 ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% endif %}
 {% if precise %}
 SET LR6 CR0 ;;
 {{ offset('LR6', 1 + 25 * cout) }}
 LD.MULT.CYCLIC LR6 {{ cr.weights }} LR11 ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
 {% endif %}
  {% for i in range(0,taps|length,2) %}{{ pair(tag ~ '_' ~ i, taps[i:i+2], interleaved and y == 0 and x == 0 and i == 8, pipelined and i == 0, paired and loop.last) }}{% endfor %}
 {% if precise %}
 {{ offset('LR7', -(taps|length // 2 + taps|length % 2) * cout) }}
 {{ offset('LR7', 1 + 25 * cout) }}
 LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% for i in range(0,taps|length,2) %}{{ pair(tag ~ '_low_' ~ i, taps[i:i+2]) }}{% endfor %}
 {% endif %}
 {% if pipelined and y == 0 and x == -1 %}
  ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 2 ; B middle_step ;;
 {% elif pipelined and y == 0 and x == 0 %}
  # LR2 is x+1 here; the branch sees its value before the increment.
  ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; BLT.S LR2 {{ cr.v9 }} middle_step ;;
   B middle_right_step ;;
  {% elif paired %}
   # Edge dispatch already identifies the last column. Advance the pixel
   # pointer in the store word and branch directly to the next dispatch.
   ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR3 1 ; INC LR2 1 ; B {{ 'next_row' if x == 1 else 'col' }} ;;
  {% else %}
  ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; BEQ LR0 CR0 advance ;;
 {% endif %}
{% endmacro %}
{% macro dispatch(y) %}
 BEQ LR2 CR0 pixel_{{ y+1 }}_0 ;;
 BEQ LR2 {{ cr.v9 }} pixel_{{ y+1 }}_2 ;;
 {% if in0_d3 > 2 %}{{ pixel(y,0) }}{% endif %}
 {{ pixel(y,-1) }}
 {{ pixel(y,1) }}
{% endmacro %}
 INC LR11 128 ; INC LR12 64 ; DEC LR15 1 ;;
 SET LR3 LR15 ;;
 {% if paired %}
 SET LR8 {{ cr.v13 }}.L ;;
 LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ; INC LR3 1 ; SET LR6 LR15 ; DEC LR8 1 ;;
 stage:
 MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR6 ; INC LR6 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ; BLT.S LR3 LR8 stage ;;
 # The pipeline has loaded the last input, but its branch has fallen through.
 MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR6 ; INC LR6 1 ;;
 {% else %}
 stage:
 LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ; INC LR3 1 ;;
 MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR3 ; BLT.S LR3 {{ cr.v13 }} stage ;;
 {% endif %}
  SET LR3 CR0 ;;
 {% if pipelined %}
   ADD LR15 LR11 LR11 ;;
   {% if paired %}SET LR14 {{ cr.offsets }}.H ;; INC LR14 255 ;; INC LR14 129 ;;{% endif %}
  LD.MULT.CYCLIC LR0 {{ cr.weights }} LR15{% if interleaved %} ; ADD LR6 LR15 LR11 ; SET LR8 CR1{% endif %} ;;
  {% if interleaved %}LD.MULT.CYCLIC LR8 {{ cr.weights }} LR6 ;;{% endif %}
 {% endif %}
 row:
 SET LR2 CR0 ;;
 col:
 SUB LR4 LR3 {{ cr.v11 }} ; ADD LR5 LR3 {{ cr.v11 }} ; BEQ LR1 CR0 top ;;
 BEQ LR1 {{ cr.v10 }} bottom ;;
 {% if pipelined %}
  BEQ LR2 CR0 pixel_1_0 ;;
  B pixel_1_2 ;;
   middle_step:
   INC LR3 1 ; INC LR4 1 ; INC LR5 1 ;;
   {% if paired %}
   # The two interior pixels share the first pixel's center input. Fold
   # that input against two different tap matrices in a single vector MAC.
   paired_middle:
   SET LR7 LR14 ; SUB LR8 LR11 CR1 ; ADD LR6 LR11 LR12 ; LD.MULT R1 LR3 {{ cr.in0 }} ;;
   DEC LR6 2 ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ; MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
   common_tap:
   MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ; INC LR7 1 ; INC LR8 1 ; BLT.S LR8 LR6 common_tap ;;
   # The high half is the scratch plane stride; the low half is its last row.
   ADD LR6 LR3 {{ cr.v13 }}.H ; ADD LR8 LR15 LR11 ; SUB LR7 LR4 CR1 ; LD.MULT.CYCLIC LR7 {{ cr.staged }} LR0 ;;
   ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.staged }} LR6 ; ADD LR7 LR10 LR10 ;;
   LD.MULT.CYCLIC LR6 {{ cr.staged }} LR8 ; INC LR7 1 ;;
   {% for p in range(2) %}
     {% set taps = [] %}
     {% for dy in [-1,0,1] %}{% for dx in [-1,0,1] if dy != 0 or dx != -p %}{% set unused = taps.append((dy,dx)) %}{% endfor %}{% endfor %}
     {% if p %}
     ADD LR8 LR15 LR11 ; {{ loadtap(taps[0], 'LR0', 'LR6') }} ;;
     ADD LR8 LR8 LR12 ;;
     {% endif %}
     MULT.RC.VE LR8 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; {{ loadtap(taps[1], 'LR11', 'LR6') }} ; INC LR2 1{% if p %} ; SET LR7 {{ cr.offsets }}.H{% endif %} ;;
     {% if p %}INC LR7 129 ;;
     {% endif %}
     {% for i in range(0,8,2) %}{{ pair('packed_pixel_' ~ p ~ '_' ~ i, taps[i:i+2], false, i == 0, i == 6) }}{% endfor %}
     ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR3 1 ; INC LR4 1 ; INC LR5 1{% if p %} ; BLT.S LR2 {{ cr.v9 }} paired_middle{% endif %} ;;
   {% endfor %}
   B pixel_1_2 ;;
   {% else %}
   {{ pixel(0,0) }}
   {% endif %}
  {{ pixel(0,-1) }}
  middle_right_step:
  INC LR3 1 ; INC LR4 1 ; INC LR5 1 ;;
  {{ pixel(0,1) }}
 {% elif in0_d2 > 2 %}{{ dispatch(0) }}{% endif %}
 top:
 {{ dispatch(-1) }}
 bottom:
 {{ dispatch(1) }}
  {% if not paired %}
  advance:
  INC LR3 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.v9 }} col ;;
  {% endif %}
  next_row:
 INC LR1 1 ; BLT.S LR1 {{ cr.v10 }} row ;;
 HALT ;;
{% elif depthwise and (stride == 1 or (stride == 2 and in0_d2 % 2 == 0 and in0_d3 % 2 == 0 and out0_d2 * 2 == in0_d2 and out0_d3 * 2 == in0_d3)) and kh == 3 and kw == 3 and padding == 1 and ib == 1 and ob == 1 and in0_d2 > 2 and in0_d3 > 2 %}
{% macro dw_pixel(y, x, advance='dw_advance') %}
dw_{{y}}_{{x}}:
{% if stride == 2 %}
{% set taps = [] %}
{% for dy in range(3) %}{% for dx in range(3) %}
{% if not (y == 0 and dy == 0 or y == 2 and dy == 2 or x == 0 and dx == 0 or x == 2 and dx == 2) %}
{% set unused = taps.append((dy * in0_d3 + dx, dy * 3 + dx)) %}
{% endif %}{% endfor %}{% endfor %}
{% endif %}
{% if stride == 2 %}
    {% if y == 1 and x == 1 %}
    INC LR5 {{ 2 + 2 * taps[0][1] }} ; MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    {% else %}
    INC LR5 {{ 2 + 2 * taps[0][1] }} ; MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST{% if taps[0][0] %} ; INC LR9 {{ taps[0][0] }}{% endif %} ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    {% endif %}
{% else %}
    SET LR5 CR0 ; SET LR14 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% endif %}
{% if stride == 2 %}
{% for tap in taps %}
    {% if tap[1] == 4 %}
    MULT.RC.VV LR8 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ 2 * (taps[loop.index][1] - tap[1]) }} ; INC LR9 {{ taps[loop.index][0] - tap[0] }} ; LD.MULT R1 LR9 {{ cr.in0 }} ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    {% else %}
    MULT.RC.VV LR14 {{ 'R1' if loop.index0 > 0 and taps[loop.index0-1][1] == 4 else 'R0' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1{% if not loop.last and taps[loop.index][0] - tap[0] <= 255 %} ; INC LR9 {{ taps[loop.index][0] - tap[0] }}{% endif %} ;;
    MULT.RC.VV LR14 {{ 'R1' if loop.index0 > 0 and taps[loop.index0-1][1] == 4 else 'R0' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{% if not loop.last %} ; LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR5 {{ 1 + 2 * (taps[loop.index][1] - tap[1] - 1) }}{% endif %} ;;
    {% if not loop.last and taps[loop.index][1] != 4 %}LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;{% endif %}
    {% endif %}
{% endfor %}
{% else %}
{% for dy in range(3) %}
{% for dx in range(3) %}
{% if not (y == 0 and dy == 0 or y == 2 and dy == 2 or x == 0 and dx == 0 or x == 2 and dx == 2) %}
    SET LR9 LR12 ;;
    {{ offset('LR9', dy * in0_d3 + dx) }}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% else %}
    INC LR5 2 ;;
{% endif %}
{% endfor %}
{% endfor %}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B {{ advance }} ;;
{% endmacro %}
{% macro dw_dispatch(y) %}
    BEQ LR10 CR0 dw_{{y}}_0 ;;
    {% if stride == 1 %}BEQ LR10 LR13 dw_{{y}}_2 ;;{% endif %}
    B dw_{{y}}_1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% if stride == 2 %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 255 ; INC LR7 255 ;;
    INC LR6 1 ; INC LR7 129 ;;
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR6 ;;
    SET LR14 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 128 ; INC LR9 10 ;;
    LD.MULT.CYCLIC LR9 {{ cr.weights }} LR8 ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.weights }} LR7 ;;
    {% endif %}
    SET LR12 CR0 ;;
    {{ offset('LR12', -in0_d3 - 1) }}
    SET LR15 CR0 ; SET LR13 CR0 ;;
    {{ offset('LR15', (out0_d3 if stride == 2 else out0_d2) - 1) }}
    {{ offset('LR13', (out0_d2 if stride == 2 else out0_d3) - 1) }}
dw_row:
    {% if stride == 2 %}SET LR10 CR0 ; BEQ LR2 CR0 dw_top_col ;;{% else %}SET LR10 CR0 ;;{% endif %}
dw_col:
    {% if stride == 2 %}
    SET LR5 CR0 ; SET LR9 LR12 ; LD.MULT R0 LR12 {{ cr.in0 }} ; BEQ LR10 CR0 dw_1_0 ;;
    {{ dw_pixel(1,1) }}
dw_advance:
    INC LR1 1 ; INC LR12 2 ; INC LR10 1 ; BLT.S LR10 LR15 dw_col ;;
    {{ offset('LR12', in0_d3 * stride - out0_d3 * stride) }}
    INC LR2 1 ; BLT.S LR2 LR13 dw_row ;;
    HALT ;;
dw_top_col:
    SET LR5 CR0 ; SET LR9 LR12 ; BEQ LR10 CR0 dw_0_0 ;;
    {{ dw_pixel(0,1,'dw_top_advance') }}
    {{ dw_pixel(0,0,'dw_top_advance') }}
    {{ dw_pixel(1,0) }}
dw_top_advance:
    INC LR1 1 ; INC LR12 2 ; INC LR10 1 ; BLT.S LR10 LR15 dw_top_col ;;
    {{ offset('LR12', in0_d3 * stride - out0_d3 * stride) }}
    INC LR2 1 ; B dw_row ;;
    {% else %}
    BEQ LR2 CR0 dw_top ;;
    {% if stride == 1 %}BEQ LR2 LR15 dw_bottom ;;{% endif %}
    {{ dw_dispatch(1) }}
dw_top:
    {{ dw_dispatch(0) }}
dw_bottom:
    {{ dw_dispatch(2) }}
{% for y in range(3) %}{% for x in range(3) %}{{ dw_pixel(y,x) }}{% endfor %}{% endfor %}
dw_advance:
    INC LR1 1 ; INC LR12 {{ stride }} ; INC LR10 1 ;;
    BGE.S LR10 {{ cr.v10 }} dw_next_row ;;
    B dw_col ;;
dw_next_row:
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.v9 }} dw_row ;;
    HALT ;;
    {% endif %}
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR12', -padding * (in0_d3 + 1) * ib) }}
out_y:
    SET LR3 CR0 ; SET LR10 CR0 ;;
    {{ offset('LR3', -padding) }}
out_x:
    SET LR5 CR0 ; SET LR14 CR0 ;;
{% for b in range(ob) %}
    {% if b > 0 %}SET LR14 CR0 ;;{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    SET LR6 LR2 ; SET LR4 LR12 ; SET LR11 CR0 ;;
ky_{{b}}:
    SET LR7 LR3 ; SET LR9 LR4 ; SET LR13 CR0 ;;
kx_{{b}}:
    BLT.S LR6 CR0 skip_{{b}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{b}} ;;
    BLT.S LR7 CR0 skip_{{b}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{b}} ;;
{% if depthwise %}
    {{ offset('LR9', b) }}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    {{ offset('LR9', -b) }}
{% else %}
{% for c in range(ib) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR8 CR0 ;;
{% if c > 0 and in0_d1 - c * 128 < 128 %}
    SET LR15 CR0 ;; {{ offset('LR15', in0_d1 - c * 128 - 1) }}
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
ic_{{b}}_{{c}}:
{% if not compact %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
{% endif %}
{% if c > 0 and in0_d1 - c * 128 < 128 %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
    INC LR8 1 ; BLT.S LR8 LR15 ic_{{b}}_{{c}} ;;
{% else %}
    SET LR15 LR8 ; INC LR8 1 ; INC LR5 1 ; MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}}_{{c}} ;;
{% endif %}
{% if not loop.last %}
    INC LR9 1 ;;
{% endif %}
{% endfor %}
    {{ offset('LR9', 1 - ib) }}
{% endif %}
    B tap_end_{{b}} ;;
skip_{{b}}:
    {{ offset('LR5', (1 if compact else 2) * (1 if depthwise else in0_d1)) }}
tap_end_{{b}}:
    INC LR7 1 ; INC LR13 1 ; {{ offset('LR9', ib) }}
    BLT.S LR13 {{ cr.v12 }} kx_{{b}} ;;
    INC LR6 1 ; INC LR11 1 ; {{ offset('LR4', in0_d3 * ib) }}
    BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR10 1 ; {{ offset('LR3', stride) }}{{ offset('LR12', stride * ib) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d3) }}
    BLT.S LR10 LR15 out_x ;;
    {{ offset('LR12', stride * ib * (in0_d3 - out0_d3)) }}
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d2 * stride - padding) }}
    BLT.S LR2 LR15 out_y ;;
    HALT ;;
{% endif %}
