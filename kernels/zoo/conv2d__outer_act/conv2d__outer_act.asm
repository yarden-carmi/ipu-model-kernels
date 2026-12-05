{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set depthwise = groups == in0_d1 and groups == out0_d1 %}
{% set interleaved = h > 32 and (cout <= 8 or cin == 64) %}
{% set precise = h > 32 and cin <= 64 and not interleaved %}
{% set compact = cin == 128 and cout % 128 == 0 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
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
{% elif depthwise and kh == 3 and kw == 3 and padding == 1 and ib == 1 and ob == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    {{ offset('LR13', out0_d2 - 1) }}
    {{ offset('LR14', out0_d3 - 1) }}
dw2_channel:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR12 CR0 ;;
dw2_group:
    SET LR5 LR3 ; SET LR6 CR0 ; SET LR7 LR12 ;;
    {% for part in range((outpack * out0_d3 + 127) // 128) %}
    SET LR8 CR0 ;;
dw2_lane_{{part}}:
    {% if stride == 1 %}BGE.S LR7 {{ cr.v9 }} dw2_zero_{{part}} ;;
    {% else %}SET LR10 CR0 ;; {{ offset('LR10', out0_d2) }}
    BGE.S LR7 LR10 dw2_zero_{{part}} ;;{% endif %}
    {% if part == (outpack * out0_d3) // 128 and (outpack * out0_d3) % 128 %}
    SET LR10 CR0 ;; {{ offset('LR10', (outpack * out0_d3) % 128) }}
    BGE.S LR8 LR10 dw2_zero_{{part}} ;;
    {% endif %}
    SET LR9 LR11 ; LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR8 {{ cr.full }}.H ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ cr.full }}.H ;;
    {% for dy in range(3) %}{% for dx in range(3) %}
    {% set tap = dy * 3 + dx %}
    {% if dy == 0 %}BEQ LR7 CR0 dw2_skip_{{part}}_{{tap}} ;;{% endif %}
    {% if dy == 2 and (out0_d2 - 1) * stride + 1 >= in0_d2 %}BEQ LR7 LR13 dw2_skip_{{part}}_{{tap}} ;;{% endif %}
    {% if dx == 0 %}BEQ LR6 CR0 dw2_skip_{{part}}_{{tap}} ;;{% endif %}
    {% if dx == 2 and (out0_d3 - 1) * stride + 1 >= in0_d3 %}BEQ LR6 LR14 dw2_skip_{{part}}_{{tap}} ;;{% endif %}
    SET LR9 LR11 ; SET LR10 LR5 ;;
    {% set delta = (dy - 1) * in0_d3 + dx - 1 %}
    INC LR9 {{ 2 + tap * 2 }}{% if delta %} ; {{ 'INC' if delta > 0 else 'DEC' }} LR10 {{ delta | abs }}{% endif %} ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ cr.full }}.H ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ cr.full }}.H ;;
dw2_skip_{{part}}_{{tap}}:
    {% endfor %}{% endfor %}
    B dw2_next_{{part}} ;;
dw2_zero_{{part}}:
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR8 {{ cr.full }}.H ;;
dw2_next_{{part}}:
    INC LR8 1 ; INC LR6 1 ; {{ offset('LR5', stride) }}
    SET LR10 CR0 ;; {{ offset('LR10', out0_d3) }}
    BLT.S LR6 LR10 dw2_continue_{{part}} ;;
    SET LR6 CR0 ; INC LR7 1 ;; {{ offset('LR5', stride * (in0_d3 - out0_d3)) }}
dw2_continue_{{part}}:
    SET LR10 CR0 ;; INC LR10 128 ;; BLT.S LR8 LR10 dw2_lane_{{part}} ;;
    SET LR10 CR0 ;; {{ offset('LR10', (out0_d2 + outpack - 1) // outpack - 1) }}
    BEQ LR4 LR10 dw2_store_last_{{part}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.H' if part == (outpack * out0_d3 + 127) // 128 - 1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B dw2_stored_{{part}} ;;
dw2_store_last_{{part}}:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.offsets ~ ('.L' if part == 0 else '.H') }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
dw2_stored_{{part}}:
    INC LR1 1 ;;
    {% endfor %}
    {{ offset('LR3', outpack * stride * in0_d3) }}
    {{ offset('LR12', outpack) }}
    INC LR4 1 ; SET LR10 CR0 ;; {{ offset('LR10', (out0_d2 + outpack - 1) // outpack) }}
    BLT.S LR4 LR10 dw2_group ;;
    INC LR2 1 ; SET LR10 CR0 ;; {{ offset('LR10', out0_d1) }}
    {{ offset('LR11', 20) }}
    BLT.S LR2 LR10 dw2_channel ;;
    HALT ;;
{% elif depthwise and (stride == 1 or (stride == 2 and in0_d2 % 2 == 0 and in0_d3 % 2 == 0 and out0_d2 * 2 == in0_d2 and out0_d3 * 2 == in0_d3)) and kh == 3 and kw == 3 and padding == 1 and ib == 1 and ob == 1 and in0_d2 > 2 and in0_d3 > 2 %}
{% macro transpose() %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR0 20 ;; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR1 ;;
    SET LR0 CR0 ; SET LR1 CR0 ;;
transpose_channel:
    SET LR3 CR0 ; SET LR4 CR0 ;;
transpose_group:
    SET LR5 LR3 ; SET LR6 CR0 ;;
    {% for part in range((outpack * out0_d3 + 127) // 128) %}
    SET LR8 CR0 ;;
transpose_lane_{{part}}:
    {% if part == (outpack * out0_d3) // 128 and (outpack * out0_d3) % 128 %}
    SET LR10 CR0 ;; INC LR10 {{ (outpack * out0_d3) % 128 }} ;;
    BGE.S LR8 LR10 transpose_zero_{{part}} ;;
    {% endif %}
    SET LR10 CR0 ;;
    {{ offset('LR10', out0_d2 * out0_d3) }}
    BGE.S LR5 LR10 transpose_zero_{{part}} ;;
    LD.MULT R0 LR5 {{ cr.staged }} ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.full }}.H ; B transpose_next_{{part}} ;;
transpose_zero_{{part}}:
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.full }}.H ;;
transpose_next_{{part}}:
    INC LR5 1 ;;
    INC LR8 1 ; SET LR10 CR0 ;; INC LR10 128 ;; BLT.S LR8 LR10 transpose_lane_{{part}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    {% endfor %}
    {{ offset('LR3', outpack * out0_d3) }}
    INC LR4 1 ; SET LR10 CR0 ;; {{ offset('LR10', (out0_d2 + outpack - 1) // outpack) }}
    BLT.S LR4 LR10 transpose_group ;;
    INC LR2 1 ; SET LR10 CR0 ;; {{ offset('LR10', out0_d1) }}
    BLT.S LR2 LR10 transpose_channel ;;
    HALT ;;
{% endmacro %}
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
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.staged }} LR1 ; B {{ advance }} ;;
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
    B transpose_start ;;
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
    B transpose_start ;;
    {% endif %}
transpose_start:
    {{ transpose() }}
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
{% for y in range(kh) %}
    SET LR7 LR3 ; SET LR9 LR4 ; SET LR13 CR0 ;;
kx_{{b}}_{{y}}:
    BLT.S LR6 CR0 skip_{{b}}_{{y}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{b}}_{{y}} ;;
    BLT.S LR7 CR0 skip_{{b}}_{{y}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{b}}_{{y}} ;;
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
ic_{{b}}_{{y}}_{{c}}:
{% if not compact %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
{% endif %}
{% if c > 0 and in0_d1 - c * 128 < 128 %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
    INC LR8 1 ; BLT.S LR8 LR15 ic_{{b}}_{{y}}_{{c}} ;;
{% else %}
    SET LR15 LR8 ; INC LR8 1 ; INC LR5 1 ; MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}}_{{y}}_{{c}} ;;
{% endif %}
{% if not loop.last %}
    INC LR9 1 ;;
{% endif %}
{% endfor %}
    {{ offset('LR9', 1 - ib) }}
{% endif %}
    B tap_end_{{b}}_{{y}} ;;
skip_{{b}}_{{y}}:
    {{ offset('LR5', (1 if compact else 2) * (1 if depthwise else in0_d1)) }}
tap_end_{{b}}_{{y}}:
    INC LR7 1 ; INC LR13 1 ; {{ offset('LR9', ib) }}
    BLT.S LR13 {{ cr.v12 }} kx_{{b}}_{{y}} ;;
    INC LR6 1 ; INC LR11 1 ; {{ offset('LR4', in0_d3 * ib) }}
{% endfor %}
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
