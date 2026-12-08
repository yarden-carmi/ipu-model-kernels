{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set depthwise = groups == in0_d1 and groups == out0_d1 %}
{# Normalize the spatial indexing of both stored ranks. #}
{% set out0_d3 = (w + 2 * padding - kw) // stride + 1 %}
{% set rank3 = h == 1 and kh == 1 and in0_d2 == w and out0_d2 == out0_d3 %}
{% set in0_d2, in0_d3 = h, w %}
{% set out0_d2 = 1 if rank3 else out0_d2 %}
{% set padding_y = 0 if rank3 else padding %}
{% set hybrid = not rank3 and groups == 1 and cin == 192 and w == 32 and cout <= 128 %}
    SET LR11 CR0 ;; DEC LR11 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR11 ; INC LR11 1 ;;
{% endfor %}
    SET LR11 CR0 ;;
{% set interleaved = h > 32 and (cout <= 8 or cin == 64) %}
{% set precise = h > 32 and cin <= 64 and not interleaved %}
{% set compact = rank3 and groups == 1 and not depthwise %}
{% set same = hybrid and stride == 1 and out0_d3 == in0_d3 and out0_d2 == in0_d2 and in0_d2 == in0_d3 %}
{% set tail_single = 2 %}
{% macro tap_rows(ky) %}{{ 128 - tail_single + cout * (1 + (ky == kh // 2)) }}{% endmacro %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{# Save the current lane while advancing the loop counter in the multiply word. #}
{% macro advance_channel(bound, label) %}
    SET LR11 LR8 ; INC LR8 1 ; INC LR5 1 ; MULT.RC.VE LR14 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; BLT.S LR8 {{ bound }} {{ label }} ;;
{% endmacro %}
{% if compact and kw == 3 and padding == 1 and out0_d3 >= 3 %}
{% set right_pad = (out0_d3 - 1) * stride + 1 >= w %}
{# One input row and one prefetched weight row feed the one-word channel loop. #}
{% macro line_pixel(tag, taps) %}
    {# Loads see the incremented pointer. Start one row before the bias. #}
    SET LR5 LR12 ;;
{% for b in range(ob) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
{% if taps[0] %}{{ offset('LR5', taps[0] * cin) }}{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
{% if ib > 1 %}
    {# Consecutive taps and channel blocks occupy consecutive input rows. #}
    SET LR9 LR2 ;;
    {{ offset('LR9', (taps[0] - 1) * ib - 1) }}
{% endif %}
{% for k in taps %}
{% for c in range(ib) %}
{% if ib == 1 %}
    {{ ['SUB LR9 LR2 CR1', 'SET LR9 LR2', 'ADD LR9 LR2 CR1'][k] }} ; SET LR8 CR0 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% else %}
    SET LR8 CR0 ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% endif %}
line_{{tag}}_{{b}}_{{k}}_{{c}}:
    {{ advance_channel(cr.v12 if loop.last else cr.v13, 'line_' ~ tag ~ '_' ~ b ~ '_' ~ k ~ '_' ~ c) }}
{% endfor %}
{% endfor %}
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE generic {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% if not loop.last %}
    {# Skip any unused trailing tap and back up from the prefetched row. #}
    {{ offset('LR5', (2 - taps[-1]) * cin - 1) }}
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;; INC LR15 128 ; SET LR14 {{ cr.offsets }} ;;
    LD.MULT.CYCLIC LR14 {{ cr.weights }} LR15 ; SET LR12 CR0 ;;
    SET LR14 CR0 ; SET LR13 {{ cr.v11 }} ; DEC LR12 1 ;;
{% for i in range(stride * ib - 1) %}
    ADD LR13 LR13 {{ cr.v11 }} ;;
{% endfor %}
    {{ offset('LR13', -(1 + right_pad) * stride * ib) }}
    DEC LR1 1 ;;
    {{ line_pixel('left', [1, 2]) }}
    INC LR2 {{ stride * ib }} ;;
line_middle:
    {{ line_pixel('mid', [0, 1, 2]) }}
    INC LR2 {{ stride * ib }} ; BLT.S LR2 LR13 line_middle ;;
{% if right_pad %}
    {{ line_pixel('right', [0, 1]) }}
{% endif %}
    HALT ;;
{% elif false %}
{% macro loadtap(tap, slot) %}
 {% set dy, dx = tap %}
 {{ ['SUB','SET','ADD'][dx+1] }} LR6 {{ ['LR4','LR3','LR5'][dy+1] }}{{ ' CR1' if dx else '' }} ; LD.MULT.CYCLIC LR6 {{ cr.staged if slot == 'LR0' else cr.in0 }} {{ slot }}
{% endmacro %}
{% macro pair(tag, taps, packed=false) %}
 {{ loadtap(taps[0], 'LR0') }} ; SET LR8 LR15 ;;
 {% if taps|length == 2 %}{{ loadtap(taps[1], 'LR11') }} ;;{% elif packed %}{{ loadtap(taps[0], 'LR11') }} ;;{% endif %}
 {% if interleaved %}
 {% if packed %}SET LR6 {{ cr.v12 }} ;; DEC LR6 1 ;;{% endif %}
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
 {% for i in range(0,taps|length,2) %}{{ pair(tag ~ '_' ~ i, taps[i:i+2], interleaved and y == 0 and x == 0 and i == 8) }}{% endfor %}
 {% if precise %}
 {{ offset('LR7', -(taps|length // 2 + taps|length % 2) * cout) }}
 {{ offset('LR7', 1 + 25 * cout) }}
 LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% for i in range(0,taps|length,2) %}{{ pair(tag ~ '_low_' ~ i, taps[i:i+2]) }}{% endfor %}
 {% endif %}
 ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; BEQ LR0 CR0 advance ;;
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
    SET LR14 {{ cr.offsets }} ;;
    LD.MULT R1 LR14 {{ cr.weights }} ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    MULT.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.MAX ; SET LR14 CR0 ;;
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B {{ advance }} ;;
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
    {% if hybrid %}SET LR13 CR0 ; SET LR15 {{ cr.offsets }} ;; INC LR13 {{ 63 - tail_single }} ; LD.MULT R1 LR15 {{ cr.weights }} ;;{% endif %}
    {% if not hybrid %}SET LR15 {{ cr.offsets }} ;; LD.MULT R1 LR15 {{ cr.weights }} ;;{% endif %}
    {% if same %}SET LR15 CR0 ;; INC LR15 128 ; SET LR14 {{ cr.v9 }} ;; {{ offset('LR14', -padding - 1) }}SET LR10 LR14 ;;{% endif %}
    SET LR12 CR0 ;;
    {{ offset('LR2', -padding_y) }}
    {% if hybrid %}{{ offset('LR12', -padding * (in0_d3 + 1) * ib) }}
    {% else %}{% for p in range(padding_y) %}
    SUB LR12 LR12 LR13 ;;
    {% endfor %}{{ offset('LR12', -padding * ib) }}{% endif %}
out_y:
    SET LR3 CR0 {% if not same %}; SET LR10 CR0 {% endif %};;
    {{ offset('LR3', -padding) }}
out_x:
    SET LR5 CR0 ; SET LR14 CR0 ;;
{% for b in range(ob) %}
    {% if b > 0 %}SET LR14 CR0 ;;{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
     INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST {% if hybrid %}; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 {% endif %};;
     {% if not hybrid %}LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;{% endif %}
     INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD {% if hybrid %}; SET LR6 LR2 ; SET LR4 LR12 {% endif %};;
     {% if not hybrid %}SET LR6 LR2 ; SET LR4 LR12 ;;{% endif %}
{% for ky in range(kh) %}
    SET LR7 LR3 ; SET LR9 LR4 ;;
{% for kx in range(kw) %}
     {% set residual = hybrid and ky == kh // 2 %}
     {% set top_edge = ky < padding_y %}
     {% set bottom_edge = (out0_d2 - 1) * stride + ky - padding_y >= in0_d2 %}
     {% set left_edge = kx < padding %}
     {% set right_edge = (out0_d3 - 1) * stride + kx - padding >= in0_d3 %}
     {% if top_edge and (not hybrid or loop.first) %}BLT.S LR6 CR0 {{ 'skip_row_' ~ b ~ '_' ~ ky if hybrid else 'skip_' ~ b ~ '_' ~ ky ~ '_' ~ kx }} ;;{% endif %}
     {% if bottom_edge and (not hybrid or loop.first) %}BGE.S LR6 {{ cr.v9 }} {{ 'skip_row_' ~ b ~ '_' ~ ky if hybrid else 'skip_' ~ b ~ '_' ~ ky ~ '_' ~ kx }} ;;{% endif %}
     {% if left_edge %}BLT.S LR7 CR0 skip_{{b}}_{{ky}}_{{kx}} ;;{% endif %}
     {% if right_edge %}BGE.S LR7 {{ cr.v10 }} skip_{{b}}_{{ky}}_{{kx}} ;;{% endif %}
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
{% if hybrid and c == 0 %}
     {# Reduce each input block directly into consecutive output lanes. #}
     LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; SET LR8 CR0 ;;
     LD.MULT R0 LR5 {{ cr.weights }} ; INC LR9 1 ;;
dot_{{b}}_{{ky}}_{{kx}}_{{c}}:
{% if residual and c == 0 %}
     INC LR5 1 ; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; LD.MULT R0 LR5 {{ cr.weights }} ;;
{% endif %}
     SET LR11 LR8 ; INC LR8 1 ; INC LR5 1 ; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR11 {{ full }} ; LD.MULT R0 LR5 {{ cr.weights }} ; BLT.S LR8 {{ cr.v11 }} dot_{{b}}_{{ky}}_{{kx}}_{{c}} ;;
{% else %}
     LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR8 CR0 ;;
{% if not hybrid and c > 0 and in0_d1 - c * 128 < 128 %}
     SET LR15 CR0 ;; {{ offset('LR15', in0_d1 - c * 128 - 1) }}
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
 ic_{{b}}_{{ky}}_{{kx}}_{{c}}:
 {% if not compact %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
{% endif %}
 {% if hybrid %}
      {{ advance_channel('LR13', 'ic_' ~ b ~ '_' ~ ky ~ '_' ~ kx ~ '_' ~ c) }}
 tail_{{b}}_{{ky}}_{{kx}}:
      {{ advance_channel(cr.v12, 'tail_' ~ b ~ '_' ~ ky ~ '_' ~ kx) }}
 {% elif c > 0 and in0_d1 - c * 128 < 128 %}
     {{ advance_channel('LR15', 'ic_' ~ b ~ '_' ~ ky ~ '_' ~ kx ~ '_' ~ c) }}
{% else %}
    {{ advance_channel(cr.v13, 'ic_' ~ b ~ '_' ~ ky ~ '_' ~ kx ~ '_' ~ c) }}
 {% endif %}
{% endif %}
{% if not loop.last and not hybrid %}
    INC LR9 1 ;;
{% endif %}
{% endfor %}
    {% if not hybrid %}{{ offset('LR9', 1 - ib) }}{% endif %}
{% endif %}
     {% if not hybrid and (top_edge or bottom_edge or left_edge or right_edge) %}B tap_end_{{b}}_{{ky}}_{{kx}} ;;
skip_{{b}}_{{ky}}_{{kx}}:
       {{ offset('LR5', (1 if compact else 2) * (1 if depthwise else in0_d1)) }}
    {% endif %}
tap_end_{{b}}_{{ky}}_{{kx}}:
    INC LR7 1 ; {{ offset('LR9', ib - (1 if hybrid else 0)) }}
{% endfor %}
row_end_{{b}}_{{ky}}:
     {% if hybrid %}INC LR6 1 ; {{ offset('LR4', in0_d3 * ib) }}
     {% elif not rank3 %}INC LR6 1 ; ADD LR4 LR4 LR13 ;;{% endif %}
{% endfor %}
     {% if not same %}SET LR15 CR0 ;; INC LR15 128 ;;{% endif %}
    MULT.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE generic {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    {% if same %}
    INC LR12 {{ ib }} ;;
    INC LR3 1 ; BLT.S LR3 LR10 out_x ;;
    INC LR2 1 ; BLT.S LR2 LR10 out_y ;;
    {% else %}
    INC LR10 1 ; {{ offset('LR3', stride) }}{{ offset('LR12', stride * ib) }}
    {% if hybrid %}SET LR15 CR0 ;; {{ offset('LR15', out0_d3) }}
    BLT.S LR10 LR15 out_x ;;
    {% else %}BLT.S LR10 {{ cr.v11 }} out_x ;;{% endif %}
     {% if rank3 %}
     {# The sole spatial row is complete; no vertical pointer update. #}
     {% else %}
     {% if hybrid %}{{ offset('LR12', stride * ib * (in0_d3 - out0_d3)) }}
    {% else %}
    {% for i in range(stride) %}ADD LR12 LR12 LR13 ;;{% endfor %}
    {% for i in range(stride * ib) %}SUB LR12 LR12 LR10 ;;{% endfor %}
    {% endif %}
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d2 * stride - padding_y) }}
     BLT.S LR2 LR15 out_y ;;
     {% endif %}
    {% endif %}
    HALT ;;
{% if hybrid %}
{% for ky in range(kh) %}
{% if ky < padding or (out0_d2 - 1) * stride + ky - padding >= in0_d2 %}
skip_row_0_{{ky}}:
    {{ offset('LR5', kw * (tap_rows(ky) | int)) }}
    B row_end_0_{{ky}} ;;
{% endif %}
{% for kx in range(kw) if kx < padding or (out0_d3 - 1) * stride + kx - padding >= in0_d3 %}
skip_0_{{ky}}_{{kx}}:
    {{ offset('LR5', tap_rows(ky) | int) }}
    INC LR9 1 ; B tap_end_0_{{ky}}_{{kx}} ;;
{% endfor %}
{% endfor %}
{% endif %}
{% endif %}
