{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set depthwise = groups == in0_d1 and groups == out0_d1 %}
{% set interleaved = h > 32 and cout <= 8 %}
{% set precise = h > 32 and cin <= 32 and not interleaved %}
{# Full-width 128x128 convolutions stream one weight row per input channel. #}
{% set compact = cin == 128 and cout == 128 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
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
{% macro pair(tag, taps) %}
 {{ loadtap(taps[0], 'LR0') }} ; SET LR8 LR15 ;;
 {% if taps|length == 2 %}{{ loadtap(taps[1], 'LR11') }} ;;{% endif %}
 {% if interleaved %}
 {% for c in range(cout) %}
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
  MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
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
 {% if interleaved %}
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
 {% for i in range(0,taps|length,2) %}{{ pair(tag ~ '_' ~ i, taps[i:i+2]) }}{% endfor %}
 {% if precise %}
 {{ offset('LR7', -(taps|length // 2 + taps|length % 2) * cout) }}
 {{ offset('LR7', 1 + 25 * cout) }}
 LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% for i in range(0,taps|length,2) %}{{ pair(tag ~ '_low_' ~ i, taps[i:i+2]) }}{% endfor %}
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; BEQ LR0 CR0 advance ;;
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
 stage:
 LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ; INC LR3 1 ;;
 MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR3 ; BLT.S LR3 {{ cr.v13 }} stage ;;
 SET LR3 CR0 ;;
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
 advance:
 INC LR3 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.v9 }} col ;;
 INC LR1 1 ; BLT.S LR1 {{ cr.v10 }} row ;;
 HALT ;;
{% else %}
    {% set pack = 1 + ((128 // out0_d2 if out0_d2 <= 128 else 1) - 1) * (1 if out0_d3 % (128 // out0_d2 if out0_d2 <= 128 else 1) == 0 else 0) %}
    SET LR0 CR0 ;;
tile:
    SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR12', -padding * (in0_d3 + 1) * ib) }}
    {% for n in range(pack * stride * ib) %}ADD LR12 LR12 LR0 ;;{% endfor %}
out_y:
    SET LR3 CR0 ; SET LR10 CR0 ;;
    {{ offset('LR3', -padding) }}
    {% for n in range(pack * stride) %}ADD LR3 LR3 LR0 ;;{% endfor %}
out_x:
    SET LR5 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
{% for b in range(ob) %}
    {% if b > 0 %}SET LR14 CR0 ;;{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ;;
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
    INC LR5 1 ; MULT.RC.VV LR14 R0 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VV LR14 R0 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ;;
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
     {# MULT reads forwarded LRs. Save the current channel as LR8 advances. #}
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
    ACTIVATE.QUANTIZE identity {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_in0 }}.L {{ cr.staged }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.staged }} ; SET LR8 LR1 ;;
    ADD LR8 LR8 {{ cr.offsets }} ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ qi }} {{ cr.staged }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.staged }} ;;
    ADD LR8 LR8 {{ cr.offsets }} ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ qi }} {{ cr.staged }} LR8 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR10 1 ; {{ offset('LR3', stride) }}{{ offset('LR12', stride * ib) }}
    SET LR15 CR0 ;; {{ offset('LR15', pack) }}
    BLT.S LR10 LR15 out_x ;;
    {{ offset('LR12', stride * ib * (in0_d3 - pack)) }}
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d2 * stride - padding) }}
    BLT.S LR2 LR15 out_y ;;
    {# Gather scalar channel values from pixel rows into packed height vectors. #}
    SET LR11 LR0 ;; SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 LR11 ;;
transpose_channel:
    SET LR4 CR0 ;;
transpose_group:
{% set pack = 1 + ((128 // out0_d2 if out0_d2 <= 128 else 1) - 1) * (1 if out0_d3 % (128 // out0_d2 if out0_d2 <= 128 else 1) == 0 else 0) %}
{% macro gather(pass) %}
    SET LR5 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;; SET LR14 CR0 ; SET LR15 CR0 ;;
    MULT.EE LR0 CR0 0 LR5 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    {% for x in range(pack) %}
    SET LR6 CR0 ; SET LR7 LR4 ;;
    {% if x %} INC LR7 {{x * ob}} ;; {% endif %}
    ADD LR7 LR7 LR2 ;;
    {% for n in range(pass) %}ADD LR7 LR7 {{ cr.offsets }} ;;{% endfor %}
    SET LR8 CR0 ;; {{ offset('LR8', out0_d2 - 1) }}
transpose_y_{{pass}}_{{x}}:
    LD.MULT R0 LR7 {{ cr.staged }} ;;
    MULT.EE LR1 CR1 0 LR5 {{ full }} {{ qi }} ; ACC.RESHAPE LRD14 LRD12 0 ;;
    {% if pack * ob <= 255 %}
    ADDBI LRD12 1 ; INC LR7 {{ pack * ob }} ; INC LR6 1 ; BLT.S LR6 LR8 transpose_y_{{pass}}_{{x}} ;;
    {% else %}
    ADDBI LRD12 1 ;;
    {{ offset('LR7', pack * ob) }}
    INC LR6 1 ;;
    BLT.S LR6 LR8 transpose_y_{{pass}}_{{x}} ;;
    {% endif %}
    {% endfor %}
{% endmacro %}
    {{ gather(0) }}
    SET LR9 LR0 ;;
    {% for n in range(3) %}ADD LR9 LR9 {{ cr.offsets }} ;;{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.staged }} LR9 ;;
    LD.MULT R0 LR9 {{ cr.staged }} ; SET LR10 LR9 ;;
    {{ offset('LR10', out0_d1) }}
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ qi }} {{ cr.staged }} LR10 ;;
    {{ gather(1) }}
    SET LR7 LR10 ;;
    {{ offset('LR7', out0_d1) }}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ qi }} {{ cr.staged }} LR7 ;;
    {{ gather(2) }}
    SET LR7 LR10 ;;
    {{ offset('LR7', out0_d1) }}
    LD.MULT R0 LR7 {{ cr.staged }} ;;
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ qi }} ; ACC.ADD ;;
    LD.MULT R0 LR9 {{ cr.staged }} ;;
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    LD.MULT R0 LR10 {{ cr.staged }} ;;
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ qi }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    {{ offset('LR3', out0_d3 // pack) }}
    INC LR0 1 ; INC LR1 1 ; SET LR8 CR0 ;; INC LR8 128 ;; BLT.S LR1 LR8 transpose_no_wrap ;;
    SET LR1 CR0 ; INC LR2 1 ;;
transpose_no_wrap:
    SET LR8 CR0 ;; {{ offset('LR8', out0_d1) }}
    BLT.S LR0 LR8 transpose_channel ;;
    SET LR0 LR11 ;; INC LR0 1 ;;
    SET LR8 CR0 ;; {{ offset('LR8', out0_d3 // pack) }}
    BLT.S LR0 LR8 tile ;;
    HALT ;;
{% endif %}
