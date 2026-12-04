{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set depthwise = groups == in0_d1 and groups == out0_d1 %}
{% set interleaved = h > 32 and (cout <= 8 or cin == 64) %}
{# v13 packs the stage loop bound into a signed half for the native-pair path. #}
{% set native_pairs = interleaved and cin == 64 and cout == 64 and in0_d2 * in0_d3 <= 32767 %}
{% set v12 = cr.v12 ~ ('.L' if native_pairs and stride == 1 and groups == 1 and kh == 3 and kw == 3 and padding == 1 else '') %}
{% set precise = h > 32 and cin <= 64 and not interleaved %}
{% set compact = cin == 128 and cout % 128 == 0 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
{% set tiled = cin >= 256 and cin % 128 == 0 and cout % 128 == 0 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 and in0_d2 % 2 == 0 and in0_d3 % 2 == 0 and in0_d3 <= 32 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% if tiled %}
{# F(2x2,3x3): B^T d B, pointwise channel mixing, then A^T M A. #}
{% set bt = [[(0,1),(2,-1)],[(1,1),(2,1)],[(1,-1),(2,1)],[(1,1),(3,-1)]] %}
{% set at = [[(0,1),(1,1),(2,1)],[(1,1),(2,-1),(3,-1)]] %}
{% set coeff_order = [0,1,2,4,5,6,7,8,9,10,11,13,14,3,12,15] %}
{% set mid = 32*ib %}
{% set padded_width = in0_d3 + 2 %}
{# Scratch: split input coefficients, split products, padded image, three reconstructed matrices. #}
{% set padded_base = mid + 32 %}
{% set generated_base = padded_base + (in0_d2+2)*padded_width*ib %}
{% set vec = 'MULT.VE LR0 CR1 0 LR0 ' ~ full ~ ' ' ~ qi %}
{% set zero = 'MULT.VE LR0 CR0 0 LR0 ' ~ full ~ ' ' ~ qi %}
{% macro split(ptr) %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} {{ ptr }} ;;
    LD.MULT R0 {{ ptr }} {{ cr.staged }} ;;
    INC {{ ptr }} 1 ; {{ vec }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} {{ ptr }} ;;
    INC {{ ptr }} 1 ;;
{% endmacro %}
{% macro combined(y, x, forward) %}
    {% set terms = [] %}
    {% for i, si in y %}{% for j, sj in x %}
        {% if forward %}
            {% set unused = terms.append(((i*padded_width+j)*ib, si*sj)) %}
        {% else %}
            {% set unused = terms.append((coeff_order.index(i*4+j)*2, si*sj)) %}
            {% set unused = terms.append((coeff_order.index(i*4+j)*2+1, si*sj)) %}
        {% endif %}
    {% endfor %}{% endfor %}
    {% macro load(delta) %}
        {% if delta %}{{ 'INC' if delta > 0 else 'DEC' }} LR8 {{ delta | abs }} ;{% endif %}
        LD.MULT R0 LR8 {{ cr.staged }}
    {% endmacro %}
    SET LR8 LR5 ;;
    {% if terms[0][0] > 255 %}INC LR8 255 ;;{% endif %}
    {{ load(terms[0][0] - (255 if terms[0][0] > 255 else 0)) }} ;;
    {% for delta, sign in terms %}
        {{ vec }} ; ACC.{{ 'ADD' if sign == 1 else 'SUB' }}{{ '.FIRST' if forward and loop.first else '' }}{% if not loop.last %} ; {{ load(terms[loop.index][0]-delta) }}{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro reconstruct(tag, terms) %}
    {% set regs = ['LR7','LR8','LR10','LR12','LR14'] %}
    {% for coefficient, sign in terms %}
    {% set p = regs[loop.index0] %}
    SET {{ p }} LR13 ;;
    {% if coefficient %}
    {% for k in range(coefficient) %}ADD {{ p }} {{ p }} {{ cr.offsets }}.L ;;{% endfor %}
    {% endif %}
    {% endfor %}
    SET LR9 CR0 ;;
reconstruct_{{ tag }}:
    {% for coefficient, sign in terms %}
    {% set p = regs[loop.index0] %}
    LD.MULT R0 {{ p }} {{ cr.weights }} ;;
    INC {{ p }} 1 ; LD.MULT R0 {{ p }} {{ cr.weights }} ; {{ vec }} ; ACC.{{ 'ADD' if sign > 0 else 'SUB' }}{{ '.FIRST' if loop.first else '' }} ;;
    INC {{ p }} 1 ; {{ vec }} ; ACC.{{ 'ADD' if sign > 0 else 'SUB' }} ;;
    {% endfor %}
    {{ split('LR6') }}
    INC LR9 1 ; BLT.S LR9 {{ cr.offsets }}.H reconstruct_{{ tag }} ;;
{% endmacro %}
{% macro mix(tag, base, count) %}
    {# Keep high*high and both first-order residual products. #}
    SET LR10 CR0 ;;
    INC LR10 {{ count }} ;;
coefficient_{{ tag }}:
    {{ zero }} ; ACC.ADD.FIRST ; SET LR6 LR9 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ base }} LR0 ;;
mix_in_{{ tag }}:
    LD.MULT R0 LR6 {{ cr.staged }} ; SET LR8 CR0 ; SET LR15 CR0 ;;
    INC LR6 1 ; LD.MULT R1 LR6 {{ cr.staged }} ; INC LR15 128 ;;
    INC LR6 1 ;;
mix_channel_{{ tag }}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; SET LR14 LR15 ; INC LR15 1 ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ base }} LR0 ;;
    SET LR14 LR8 ; INC LR8 1 ; INC LR5 1 ; MULT.RC.VE LR0 LR14 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ base }} LR0 ; BLT.S LR8 {{ cr.v11 }}.L mix_channel_{{ tag }} ;;
    INC LR12 1 ; BLT.S LR12 {{ cr.v12 }}.H mix_in_{{ tag }} ;;
    {{ split('LR7') }}
    INC LR9 {{ 2*ib }} ; DEC LR10 1 ; BLT.S CR1 LR10 coefficient_{{ tag }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    {{ offset('LR4', padded_base) }}
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
pad_y:
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
pad_x:
    BLT.S LR1 CR0 pad_zero ;;
    BGE.S LR1 {{ cr.v9 }}.L pad_zero ;;
    BLT.S LR2 CR0 pad_zero ;;
    BGE.S LR2 {{ cr.v10 }}.L pad_zero ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ vec }} ; ACC.ADD.FIRST ; INC LR3 1 ; B pad_store ;;
pad_zero:
    {{ zero }} ; ACC.ADD.FIRST ;;
pad_store:
    SET LR5 CR0 ;;
pad_block:
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR4 ;;
    INC LR4 1 ; INC LR5 1 ; BEQ LR5 {{ cr.v13 }}.L pad_advance ;;
    BLT.S LR1 CR0 pad_block ;;
    BGE.S LR1 {{ cr.v9 }}.L pad_block ;;
    BLT.S LR2 CR0 pad_block ;;
    BGE.S LR2 {{ cr.v10 }}.L pad_block ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ vec }} ; ACC.ADD.FIRST ; INC LR3 1 ; B pad_block ;;
pad_advance:
    INC LR2 1 ; BLT.S LR2 {{ cr.v10 }}.L pad_x ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.v9 }}.L pad_y ;;

    SET LR11 CR0 ; SET LR13 CR0 ;;
output_block:
    SET LR6 CR0 ;;
    {{ offset('LR6', generated_base) }}
    {{ reconstruct('top', [(1,1),(2,1),(0,-1)]) }}
    {{ reconstruct('left', [(3,1),(7,1),(0,-1)]) }}
    {{ reconstruct('diagonal', [(11,1),(12,1),(3,-1),(7,-1),(0,1)]) }}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    {{ offset('LR3', padded_base) }}
    SET LR4 LR11 ;;
tile:
    SET LR5 LR3 ; SET LR6 CR0 ; SET LR10 CR0 ;;
transform_in:
{% for c in coeff_order %}
    {{ combined(bt[c//4], bt[c%4], true) }}
    {{ split('LR6') }}
    {% if not loop.last %}INC LR6 {{ (ib-1)*2 }} ;;{% endif %}
{% endfor %}
    SET LR6 LR10 ; INC LR5 1 ;;
    INC LR6 2 ;;
    INC LR10 2 ; BLT.S LR10 {{ cr.v12 }}.L transform_in ;;

    SET LR5 LR13 ; SET LR9 CR0 ; SET LR7 CR0 ;;
    {{ offset('LR7', mid) }}
    {{ mix('stored', cr.weights, 13) }}
    SET LR5 CR0 ;;
    {{ offset('LR5', generated_base) }}
    {{ mix('generated', cr.staged, 3) }}

    SET LR7 LR13 ; SET LR5 CR0 ;;
    ADD LR7 LR7 {{ cr.v11 }}.H ;;
    {{ offset('LR5', mid) }}
    SET LR6 LR4 ;;
{% for i in range(2) %}{% for j in range(2) %}
    LD.MULT R0 LR7 {{ cr.weights }} ;;
    {{ vec }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    {{ vec }} ; ACC.ADD ; DEC LR7 1 ;;
    {{ combined(at[i], at[j], false) }}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    {% if j == 0 %}INC LR6 {{ ob }} ;;{% elif i == 0 %}{{ offset('LR6', (in0_d3-1)*ob) }}{% endif %}
{% endfor %}{% endfor %}
    INC LR3 {{ 2*ib }} ; INC LR4 {{ 2*ob }} ; INC LR1 2 ; BLT.S LR1 {{ cr.v10 }}.H tile ;;
    {{ offset('LR3', (in0_d3+4)*ib) }}
    {{ offset('LR4', in0_d3*ob) }}
    SET LR1 CR0 ; INC LR2 2 ; BLT.S LR2 {{ cr.v9 }}.H tile ;;
    ADD LR13 LR7 CR1 ;;
    INC LR13 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.v13 }}.H output_block ;;
    HALT ;;
{% elif cin <= 64 and cout <= 128 and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
{% macro loadtap(tap, slot) %}
 {% set dy, dx = tap %}
 {{ ['SUB','SET','ADD'][dx+1] }} LR6 {{ ['LR4','LR3','LR5'][dy+1] }}{{ ' CR1' if dx else '' }} ; LD.MULT.CYCLIC LR6 {{ cr.staged if slot == 'LR0' else cr.in0 }} {{ slot }}
{% endmacro %}
{% macro pair(tag, taps, native=false) %}
 {{ loadtap(taps[0], 'LR0') }} ; SET LR8 LR15 ;;
 {% if taps|length == 2 %}{{ loadtap(taps[1], 'LR11') }}{% if native %} ; BNE {{ qi }} {{ cr.v12 }}.H dot_{{ tag }}{% endif %} ;;{% elif interleaved and cin == 64 %}{{ loadtap(taps[0], 'LR11') }} ;;{% endif %}
 {% if interleaved %}
 {% if native %}
 {# E1 uses native packed tap pairs; other formats keep both digits. #}
 ADD LR7 LR7 {{ cr.v13 }}.H ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 SET LR6 {{ v12 }} ;;
 DEC LR6 1 ;;
 native_{{ tag }}:
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 LR6 native_{{ tag }} ;;
 SUB LR7 LR7 {{ cr.v13 }}.H ; LD.MULT R0 LR7 {{ cr.weights }} ; B end_{{ tag }} ;;
 {% endif %}
 {% if cin == 64 and taps|length == 1 %}
 SET LR6 {{ v12 }} ;;
 DEC LR6 1 ;;
 dot_{{ tag }}:
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 2 ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 LR6 dot_{{ tag }} ;;
 {% else %}
 {% if cout > 8 %}dot_{{ tag }}:{% endif %}
 {% for c in range(cout if cout <= 8 else 1) %}
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
  MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }}{% if cout > 8 %} ; BLT.S LR8 {{ v12 }} dot_{{ tag }}{% endif %} ;;
 {% endfor %}
 {% endif %}
 {% elif cout <= 32 %}
 {% for c in range(cout) %}
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% endfor %}
 {% else %}
 dot_{{ tag }}:
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ; BLT.S LR8 {{ cr.v12 }} dot_{{ tag }} ;;
 {% endif %}
 {% if native %}end_{{ tag }}:{% endif %}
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
 {% for i in range(0,taps|length,2) %}{{ pair(tag ~ '_' ~ i, taps[i:i+2], native_pairs and i+1 < taps|length and i < 4) }}{% endfor %}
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
  MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR3 ; BLT.S LR3 {{ cr.v13 }}{{ '.L' if native_pairs else '' }} stage ;;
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
