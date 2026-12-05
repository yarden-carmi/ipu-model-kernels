{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set depthwise = groups == in0_d1 and groups == out0_d1 %}
{% set interleaved = h > 32 and (cout <= 8 or cin == 64) %}
{# One tap pair uses native row quantization in fold(); the others keep both digits. #}
{% set native_pair = interleaved and cin == 64 and cout == 64 %}
{% set short_plane = native_pair and in0_d2 * in0_d3 < 32768 %}
{% set plane_end = cr.v13 ~ ('.L' if short_plane else '') %}
{% set precise = h > 32 and cin <= 64 and not interleaved %}
{% set compact = cin == 128 and cout % 128 == 0 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
{% set partial = cin == 64 and cout % 128 == 0 and groups == 1 and stride == 2 and kh == 3 and kw == 3 and padding == 1 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% if cin <= 64 and cout <= 128 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
{% macro loadtap(tap, slot) %}
 {% set dy, dx = tap %}
   {{ ['SUB','SET','ADD'][dx+1] }} LR6 {{ ['LR4','LR3','LR5'][dy+1] }}{{ ' CR1' if dx else '' }} ; LD.MULT.CYCLIC LR6 {{ cr.staged if slot == 'LR0' else cr.in0 }} {{ slot }}
{% endmacro %}
{% macro dot_single(label, next_x=false, dense=false) %}
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 {{ 1 if dense else 2 }} ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 {{ cr.v12 }}.H {{ label }}{% if next_x %} ; SET LR6 LR3{% endif %} ;;
{% endmacro %}
{% macro pair(tag, taps, single=false, packed_digit=false, next_x=false, preloaded=false, dense=false) %}
 {% if not preloaded %}{{ loadtap(taps[0], 'LR0') }} ; SET LR8 LR15 ;;{% endif %}
  {% if packed_digit %}
 {# The second cyclic slot has independent metadata for the scaled input. #}
   {% if short_plane %}
   ADD LR6 LR6 {{ cr.v13 }}.H ; INC LR4 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR6 {{ cr.staged }} LR11 ;;
   {% else %}
   ADD LR6 LR6 {{ plane_end }} ; INC LR4 1 ; INC LR5 1 ;;
   INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.staged }} LR11 ;;
   {% endif %}
  {% elif taps|length == 2 %}{{ loadtap(taps[1], 'LR11') }}{% if preloaded %} ; SET LR8 LR15{% endif %} ;;{% endif %}
  {% if interleaved %}
  {% if cout > 8 %}dot_{{ tag }}:{% endif %}
  {% for c in range(cout if cout <= 8 else 1) %}
   {% if single %}
      {{ dot_single('dot_' ~ tag, next_x, dense) }}
  {% else %}
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }}{% if cout > 8 %} ; BLT.S LR8 {{ cr.v12 }}.L dot_{{ tag }}{% endif %} ;;
  {% endif %}
 {% endfor %}
 {% elif cout <= 32 %}
 {% for c in range(cout) %}
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% endfor %}
 {% else %}
 dot_{{ tag }}:
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 {{ cr.v12 }} dot_{{ tag }} ;;
  {% endif %}
{% endmacro %}
{% macro pixel(y, x, scaled=false) %}
 {% set tag = (y+1) ~ '_' ~ (x+1) ~ ('_scaled' if scaled else '') %}
 {% set idx = (y+1)*3+x+1 %}
   {% set starts = ['CR0', 'LR9', 'LR10', 'LR13', 'LR14', cr.full ~ '.H', cr.tail ~ '.H', cr.offsets ~ '.L', cr.offsets ~ '.H'] %}
   {% set taps = [] %}
  {% if native_pair and not y and not x %}
   {% set taps = [(-1,-1),(0,-1),(-1,0),(-1,1),(1,-1),(1,0),(0,1),(1,1),(0,0)] %}
  {% else %}
 {% for dy in [-1,0,1] if not y or dy != y %}
 {% for dx in [-1,0,1] if not x or dx != x %}
   {% set unused = taps.append((dy,dx)) %}
  {% endfor %}
  {% endfor %}
  {% endif %}
   pixel_{{ tag }}:
  {% if native_pair %}
  {% if idx == 4 %}
   MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ADD LR8 LR9 LR11 ; SET LR7 LR14 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
  {% else %}
  {% if idx == 2 %}
  SUB LR7 LR13 LR11 ;;
   DEC LR7 128 ; ADD LR6 LR11 LR11 ;;
  {% else %}
    SET LR7 {{ starts[idx] }} ; ADD LR6 LR11 LR11 ;;
  {% endif %}
   MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ADD LR8 LR6 LR11 ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
  {% endif %}
   MULT.RC.VE LR8 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; {{ loadtap(taps[0], 'LR0') }}{% if y and not x %} ; BNE LR10 {{ cr.qf_in0 }}.L edge_e2_{{ tag }}{% endif %} ;;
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
    {% for i in range(0,taps|length,2) %}
    {% set packed_digit = native_pair and not y and not x and i == 8 %}
    {% set single = packed_digit or (native_pair and (i == (4 if taps|length >= 6 else 2) or (not y and not x and i == 2) or (y and not x and i == 0))) or (scaled and i == 6) %}
    {% if native_pair and y and not x and i == 0 %}
           {{ pair(tag ~ '_' ~ i, taps[i:i+2], true, false, false, true) }}
           B edge_done_{{ tag }} ;;
    edge_e2_{{ tag }}:
           {{ pair(tag ~ '_e2_' ~ i, taps[i:i+2], false, false, false, true) }}
    edge_done_{{ tag }}:
    {% else %}
           {{ pair(tag ~ '_' ~ i, taps[i:i+2], single, packed_digit, loop.last and native_pair and not y and x != 1, native_pair and i == 0, scaled and packed_digit) }}
    {% endif %}
   {% endfor %}
 {% if precise %}
 {{ offset('LR7', -(taps|length // 2 + taps|length % 2) * cout) }}
 {{ offset('LR7', 1 + 25 * cout) }}
 LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% for i in range(0,taps|length,2) %}{{ pair(tag ~ '_low_' ~ i, taps[i:i+2]) }}{% endfor %}
 {% endif %}
    {% if scaled %}
      {# Multiply both accumulator digits by both inverse-scale digits before ReLU. #}
       SET LR6 {{ plane_end }} ;;
     INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.staged }} LR6 ;;
     LD.MULT.CYCLIC LR6 {{ cr.staged }} LR0 ;;
     MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.staged }} LR6 ;;
     LD.MULT.CYCLIC LR6 {{ cr.staged }} LR11 ; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
      MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
      MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
      MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; SET LR6 LR3 ;;
    {% endif %}
    {% if native_pair and idx == 4 %}
     ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR3 1 ; INC LR2 1 ; BNE LR2 {{ cr.v9 }}.H pixel_{{tag}} ;;
     {% if scaled %}
     LD.MULT.CYCLIC LR0 {{ cr.weights }} LR9 ; SET LR7 CR1 ;;
     ADD LR8 LR9 LR11 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR8 ; B pixel_1_2 ;;
     {% endif %}
   {% elif native_pair and not y and x != 1 %}
   {# The last pair saves the current address so the store can advance both counters. #}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR3 1 ; INC LR2 1 ; B advance_middle ;;
   {% else %}
   ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B advance ;;
   {% endif %}
{% endmacro %}
{% macro dispatch(y) %}
  BEQ LR2 CR0 pixel_{{ y+1 }}_0 ;;
  BEQ LR2 {{ cr.v9 }}.L pixel_{{ y+1 }}_2 ;;
  {% if native_pair and not y and in0_d3 > 2 %}
    B advance_middle ;;
  {# Interior pixels reuse the row dispatch until they reach the right edge. #}
  advance_middle:
     SUB LR4 LR3 {{ cr.v11 }} ; ADD LR5 LR3 {{ cr.v11 }} ; BNE LR10 {{ cr.qf_in0 }}.L enter_scaled ;;
  {% endif %}
 {% if in0_d3 > 2 %}{{ pixel(y,0) }}{% endif %}
 {{ pixel(y,1) }}
  {{ pixel(y,-1) }}
  {% if native_pair and not y and in0_d3 > 2 %}
  enter_scaled:
    SUB LR7 LR14 LR15 ;;
    DEC LR7 3 ;;
   LD.MULT.CYCLIC LR7 {{ cr.weights }} LR9 ;;
   INC LR7 1 ; ADD LR8 LR9 LR11 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR8 ;;
  {{ pixel(0,0,true) }}
  {% endif %}
{% endmacro %}
 INC LR11 128 ; INC LR12 64 ; DEC LR15 1 ;;
 SET LR3 LR15 ;;
 {% if native_pair and in0_d2 > 2 and in0_d3 > 2 %}
  {# The shifted plane occupies rows [0,n). The scaled plane starts at n;
     its unused pixel 0 serves as the temporary for inverse channel scaling. #}
     SET LR8 {{ plane_end }} ; SET LR6 {{ cr.offsets }}.H ;;
    {{ offset('LR6', 4 * cout + 2) }}
    LD.MULT R0 LR6 {{ cr.weights }} ;;
 LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR11 ; SET LR6 CR0 ;;
 {% macro store_staged(prefetch) %}
   MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR3 ; INC LR3 1 ; INC LR8 1{% if prefetch %} ; INC LR6 1{% endif %} ;;
    MULT.RC.VE LR11 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR8{% if prefetch %} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR11 ; BLT.S LR6 {{ plane_end }} stage{% endif %} ;;
 {% endmacro %}
 stage:
 {# Before the scaled store, advance the lookahead; peel the last input row. #}
 {{ store_staged(true) }}
 {{ store_staged(false) }}
 {% else %}
 stage:
 LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ; INC LR3 1 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR3 ; BLT.S LR3 {{ plane_end }} stage ;;
 {% endif %}
 SET LR3 CR0 ;;
 {% if native_pair %}
   ADD LR6 LR11 LR11 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR6 ;;
    ADD LR8 LR6 LR11 ; SET LR7 CR1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR8 {% if in0_d2 > 2 and in0_d3 > 2 %}; BEQ LR10 {{ cr.qf_in0 }}.L row{% endif %} ;;
    {% if in0_d2 > 2 and in0_d3 > 2 %}
    SET LR14 {{ cr.offsets }}.H ;;
    {{ offset('LR14', 4 * cout + 5) }}
    {% endif %}
 {% endif %}
 row:
 SET LR2 CR0 ;;
 col:
 SUB LR4 LR3 {{ cr.v11 }} ; ADD LR5 LR3 {{ cr.v11 }} ; BEQ LR1 CR0 top ;;
 BEQ LR1 {{ cr.v10 }} bottom ;;
 {% if in0_d2 > 2 %}{{ dispatch(0) }}{% endif %}
 top:
 {{ dispatch(-1) }}
 bottom:
  {{ dispatch(1) }}
   {% if native_pair and in0_d2 > 2 and in0_d3 <= 2 %}
   advance_middle:
   SUB LR4 LR3 {{ cr.v11 }} ; ADD LR5 LR3 {{ cr.v11 }} ; BEQ LR2 {{ cr.v9 }}.L pixel_1_2 ;;
  B pixel_1_{{ 1 if in0_d3 > 2 else 2 }} ;;
  {% endif %}
 advance:
 INC LR3 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.v9 }}.L col ;;
 INC LR1 1 ; BLT.S LR1 {{ cr.v10 }} row ;;
   HALT ;;
{% elif depthwise and stride == 1 and kh == 3 and kw == 3 and padding == 1 and ib == 1 and ob == 1 and in0_d2 > 2 and in0_d3 > 2 %}
{% macro dw_pixel(y, x) %}
dw_{{y}}_{{x}}:
    SET LR5 CR0 ; SET LR14 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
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
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B dw_advance ;;
{% endmacro %}
{% macro dw_dispatch(y) %}
    BEQ LR10 CR0 dw_{{y}}_0 ;;
    BEQ LR10 LR13 dw_{{y}}_2 ;;
    B dw_{{y}}_1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR12', -in0_d3 - 1) }}
    SET LR15 CR0 ; SET LR13 CR0 ;;
    {{ offset('LR15', out0_d2 - 1) }}
    {{ offset('LR13', out0_d3 - 1) }}
dw_row:
    SET LR10 CR0 ;;
dw_col:
    BEQ LR2 CR0 dw_top ;;
    BEQ LR2 LR15 dw_bottom ;;
    {{ dw_dispatch(1) }}
dw_top:
    {{ dw_dispatch(0) }}
dw_bottom:
    {{ dw_dispatch(2) }}
{% for y in range(3) %}{% for x in range(3) %}{{ dw_pixel(y,x) }}{% endfor %}{% endfor %}
dw_advance:
    INC LR1 1 ; INC LR12 1 ; INC LR10 1 ;;
    BGE.S LR10 {{ cr.v10 }} dw_next_row ;;
    B dw_col ;;
dw_next_row:
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.v9 }} dw_row ;;
    HALT ;;
{% else %}
{% set hoist_y = kw >= 3 and padding > 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR12', -padding * (in0_d3 + 1) * ib) }}
    SET LR5 CR0 ; SET LR14 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
out_y:
    SET LR3 CR0 ; SET LR10 CR0 ;;
    {{ offset('LR3', -padding) }}
out_x:
{% for b in range(ob) %}
    {% if b > 0 %}SET LR14 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;{% endif %}
    INC LR5 1 ; SET LR11 CR0 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; SET LR6 LR2 ; SET LR4 LR12 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD {% if compact or partial %}; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14{% endif %} ;;
ky_{{b}}:
{% if hoist_y %}
    BLT.S LR6 CR0 skip_row_{{b}} ;;
    {% if (out0_d2 - 1) * stride - padding + kh > in0_d2 %}
    BGE.S LR6 {{ cr.v9 }}.L skip_row_{{b}} ;;
    {% endif %}
{% endif %}
    SET LR7 LR3 ; SET LR9 LR4 ; SET LR13 CR0 {% if partial %}; BLT.S LR3 CR0 skip_{{b}}{% endif %} ;;
kx_{{b}}:
{% if padding > 0 and not hoist_y %}
    BLT.S LR6 CR0 skip_{{b}} ;;
{% endif %}
{% if not hoist_y and (out0_d2 - 1) * stride - padding + kh > in0_d2 %}
    BGE.S LR6 {{ cr.v9 }}.L skip_{{b}} ;;
{% endif %}
{% if padding > 0 and not partial %}
    BLT.S LR7 CR0 skip_{{b}} ;;
{% endif %}
{% if (out0_d3 - 1) * stride - padding + kw > in0_d3 %}
    BGE.S LR7 {{ cr.v10 }}.L skip_{{b}} ;;
{% endif %}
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
     {% if not (compact or partial) or not loop.first %}LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;{% endif %}
 ic_{{b}}_{{c}}:
  {% if partial %}
      {# Finish the residual prefix, then stream native rows one MULT per channel. #}
      MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
      MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; SET LR15 LR8 ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }}.H ic_{{b}}_{{c}} ;;
  native_ic_{{b}}_{{c}}:
      MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 2 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; SET LR15 LR8 ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }}.L native_ic_{{b}}_{{c}} ;;
 {% else %}
{% if not compact %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
{% endif %}
{% if c > 0 and in0_d1 - c * 128 < 128 %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
    INC LR8 1 ; BLT.S LR8 LR15 ic_{{b}}_{{c}} ;;
{% else %}
     SET LR15 LR8 ; INC LR8 1 ; INC LR5 1 ; MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}}_{{c}} ;;
 {% endif %}
 {% endif %}
{% if not loop.last %}
    INC LR9 1 ;;
{% endif %}
{% endfor %}
    {{ offset('LR9', 1 - ib) }}
{% endif %}
tap_end_{{b}}:
    INC LR7 1 ; INC LR13 1 ; INC LR9 {{ ib }} ; BLT.S LR13 {{ cr.v12 }} kx_{{b}} ;;
row_end_{{b}}:
    {% if in0_d3 * ib <= 255 %}
    INC LR6 1 ; INC LR11 1 ; INC LR4 {{ in0_d3 * ib }} ; BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
    {% else %}
    {{ offset('LR4', in0_d3 * ib) }}
    INC LR6 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
    {% endif %}
    SET LR15 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 {% if loop.last %}; SET LR5 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14{% endif %} ;;
{% endfor %}
    INC LR10 1 ; INC LR3 {{ stride }} ; INC LR12 {{ stride * ib }} ; BLT.S LR10 {{ cr.v10 }}.H out_x ;;
    {{ offset('LR12', stride * ib * (in0_d3 - out0_d3)) }}
    INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.v9 }}.H out_y ;;
    HALT ;;
{% for b in range(ob) %}
skip_{{b}}:
    {{ offset('LR5', (1 if compact else 2) * (1 if depthwise else in0_d1)) }}
    {% if compact or partial %}LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;{% endif %} B tap_end_{{b}} ;;
{% if hoist_y %}
skip_row_{{b}}:
    {{ offset('LR5', kw * (1 if compact else 2) * (1 if depthwise else in0_d1)) }}
    {% if compact or partial %}LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;{% endif %} B row_end_{{b}} ;;
{% endif %}
{% endfor %}
{% endif %}
