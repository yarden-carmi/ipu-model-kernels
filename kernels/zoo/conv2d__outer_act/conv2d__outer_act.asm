{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set depthwise = groups == in0_d1 and groups == out0_d1 %}
{% set interleaved = h > 32 and (cout <= 8 or cin == 64) %}
{# One tap pair uses native row quantization in fold(); the others keep both digits. #}
{% set native_pair = interleaved and cin == 64 and cout == 64 %}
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
{% macro pair(tag, taps, single=false, packed_digit=false, next_x=false, preloaded=false, e1_single=false) %}
 {% if not preloaded %}{{ loadtap(taps[0], 'LR0') }} ; SET LR8 LR15 ;;{% endif %}
 {% if packed_digit %}
 {# The second cyclic slot has independent metadata for the scaled input. #}
 ADD LR6 LR6 {{ cr.v13 }} ; LD.MULT.CYCLIC LR6 {{ cr.staged }} LR11 ;;
 {% elif taps|length == 2 %}{{ loadtap(taps[1], 'LR11') }}{% if preloaded %} ; SET LR8 LR15{% endif %}{% if e1_single %} ; BEQ LR10 {{ cr.qf_in0 }}.L single_{{ tag }}{% endif %} ;;{% endif %}
  {% if interleaved %}
 {% if cout > 8 %}dot_{{ tag }}:{% endif %}
  {% for c in range(cout if cout <= 8 else 1) %}
  {% if single %}
   MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 {{ cr.v12 }}.H dot_{{ tag }}{% if next_x %} ; SET LR6 LR3{% endif %} ;;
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
  {% if e1_single %}
  B after_{{ tag }} ;;
  single_{{ tag }}:
  MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 {{ cr.v12 }}.H single_{{ tag }} ;;
  after_{{ tag }}:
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
  {% if native_pair %}
  {% if idx == 2 %}
  SUB LR7 LR13 LR11 ;;
  DEC LR7 128 ; ADD LR6 LR11 LR11 ;;
  {% else %}
  SET LR7 {{ starts[idx] }} ; ADD LR6 LR11 LR11 ;;
  {% endif %}
  MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ADD LR8 LR6 LR11 ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
  MULT.RC.VE LR8 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; {{ loadtap(taps[0], 'LR0') }} ;;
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
     {{ pair(tag ~ '_' ~ i, taps[i:i+2], packed_digit or (native_pair and i == (4 if taps|length >= 6 else 2)), packed_digit, loop.last and native_pair and not y and x != 1, native_pair and i == 0, native_pair and not y and not x and i == 2) }}
   {% endfor %}
 {% if precise %}
 {{ offset('LR7', -(taps|length // 2 + taps|length % 2) * cout) }}
 {{ offset('LR7', 1 + 25 * cout) }}
 LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% for i in range(0,taps|length,2) %}{{ pair(tag ~ '_low_' ~ i, taps[i:i+2]) }}{% endfor %}
 {% endif %}
   {% if native_pair and not y and x != 1 %}
   {# The last pair saves the current address so the store can advance both counters. #}
   ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR3 1 ; INC LR2 1 ; B advance_middle ;;
   {% else %}
   ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B advance ;;
   {% endif %}
{% endmacro %}
{% macro dispatch(y) %}
  BEQ LR2 CR0 pixel_{{ y+1 }}_0 ;;
  BEQ LR2 {{ cr.v9 }} pixel_{{ y+1 }}_2 ;;
  {% if native_pair and not y and in0_d3 > 2 %}
  B pixel_1_1 ;;
  {# Interior pixels reuse the row dispatch until they reach the right edge. #}
  advance_middle:
   SUB LR4 LR3 {{ cr.v11 }} ; ADD LR5 LR3 {{ cr.v11 }} ; BEQ LR2 {{ cr.v9 }} pixel_1_2 ;;
  {% endif %}
 {% if in0_d3 > 2 %}{{ pixel(y,0) }}{% endif %}
 {{ pixel(y,-1) }}
 {{ pixel(y,1) }}
{% endmacro %}
 INC LR11 128 ; INC LR12 64 ; DEC LR15 1 ;;
 SET LR3 LR15 ;;
 {% if native_pair and in0_d2 > 2 and in0_d3 > 2 %}
 {# Read 1/32 from the final weight row. The scaled plane starts at n-1:
    its unused pixel 0 shares a slot with the last normal row, written later. #}
 SET LR6 {{ cr.offsets }}.H ; SET LR8 {{ cr.v13 }} ;;
 DEC LR8 1 ;;
 {{ offset('LR6', 4 * cout + 2) }}
 LD.MULT R0 LR6 {{ cr.weights }} ;;
 {% endif %}
 stage:
 LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ; INC LR3 1 ;;
 {% if native_pair and in0_d2 > 2 and in0_d3 > 2 %}
 MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR3 ; INC LR8 1 ;;
 MULT.RC.VE LR11 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR8 ; BLT.S LR3 {{ cr.v13 }} stage ;;
 {% else %}
 MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR3 ; BLT.S LR3 {{ cr.v13 }} stage ;;
 {% endif %}
 SET LR3 CR0 ;;
 {% if native_pair %}
 ADD LR6 LR11 LR11 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR6 ;;
 ADD LR8 LR6 LR11 ; SET LR7 CR1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR8 ;;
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
   SUB LR4 LR3 {{ cr.v11 }} ; ADD LR5 LR3 {{ cr.v11 }} ; BEQ LR2 {{ cr.v9 }} pixel_1_2 ;;
  B pixel_1_{{ 1 if in0_d3 > 2 else 2 }} ;;
  {% endif %}
 advance:
 INC LR3 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.v9 }} col ;;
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
 {% if partial %}
     {% for digit in [0, 1, 2] %}
     MULT.RC.VE LR14 {{ 'LR15' if digit else 'LR8' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ 2 if digit == 2 else 1 }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14{% if digit %} ; SET LR15 LR8 ; INC LR8 1{% endif %}{% if digit == 2 %} ; BLT.S LR8 {{ cr.v13 }} ic_{{b}}_{{c}}{% endif %} ;;
     {% endfor %}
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
