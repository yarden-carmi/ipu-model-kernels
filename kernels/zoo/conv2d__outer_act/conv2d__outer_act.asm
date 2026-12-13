{% set ic = (in0_d1 + 127) // 128 %}
{% set oc = (out0_d3 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set fast = (ic == 1 or (ic == 2 and oc <= 2)) and not bias and not padding and stride == 1 and kh <= 3 and kw <= 3 and (out0_d3 - 1) % 128 >= 2 %}
{% set compact = fast and cin >= 96 and ic == 1 and kw == 3 and out0_d3 % 128 != 3 %}

{% macro adjust(reg, amount) %}
{% for i in range(0, amount | abs, 255) %}
    {{ 'INC' if amount > 0 else 'DEC' }} {{ reg }} {{ [255, (amount | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}

{# Split coefficients are retained for the whole spatial segment. Each
   product reduces a channel chunk directly into its final spatial lane. #}
{% macro dot(bank) %}
    MULT.RC.VV LR0 {{ bank }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR12 {{ full }} ;
{% endmacro %}

{% macro tap(chunk, x, n) %}
    {% set origin = 128 * chunk * stride + x - padding %}
    {% set lo = [0, (-origin + stride - 1) // stride] | max %}
    {% set hi = [n, (in0_d3 - origin + stride - 1) // stride] | min %}
    {% if hi <= lo %}
    INC LR7 {{ 2 * ic }} ;;
    {% else %}
    SET LR9 LR10 ; SET LR14 CR0 ;;
    {{ adjust('LR9', (x - padding + lo * stride) * ic) }}
    SET LR15 CR0 ;;
    {% if hi - lo > 1 and hi != 2 %}INC LR15 {{ hi - 2 }} ;;{% endif %}
tap_{{ chunk }}_{{ x }}:
    LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ; SET LR11 LR9 ; SET LR12 CR0 ;;
    LD.MULT R1 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 {% if lo != 1 %}; {{ 'INC' if lo > 1 else 'DEC' }} LR12 {{ (lo - 1) | abs }}{% endif %} ;;
    {% if hi - lo > 1 %}
pixel_{{ chunk }}_{{ x }}:
    {{ dot('R0') }} INC LR12 1 ;;
    {{ dot('R1') }} LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; INC LR11 {{ stride * ic }} ; BLT.S LR12 LR15 pixel_{{ chunk }}_{{ x }} ;;
    {% endif %}
    {{ dot('R0') }} INC LR12 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR12 {{ full }} {% if ic > 1 %}; INC LR14 1 ; INC LR9 1{% endif %} ;;
    {% if ic > 1 %} BLT.S LR14 {{ cr.ic }} tap_{{ chunk }}_{{ x }} ;;{% endif %}
    {% endif %}
{% endmacro %}

{% macro block(chunk) %}
    {% set n = [128, out0_d3 - 128 * chunk] | min %}
    SET LR7 LR2 ; SET LR5 LR3 ; SET LR6 LR4 ;;
    DEC LR7 1 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ; SET LR8 CR0 ;;
    LD.MULT R1 LR7 {{ cr.weights }} ; INC LR7 1 ; INC LR8 128 ; SET LR13 CR0 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.EE LR8 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
ky_{{ chunk }}:
    {% if padding %}
    BLT.S LR5 CR0 skip_{{ chunk }} ;;
    BGE.S LR5 {{ cr.height }} skip_{{ chunk }} ;;
    {% endif %}
    SET LR10 LR6 ;;
    {{ adjust('LR10', 128 * chunk * stride * ic) }}
    {% for x in range(kw) %}{{ tap(chunk, x, n) }}{% endfor %}
    {% if padding %}
    B next_{{ chunk }} ;;
skip_{{ chunk }}:
    INC LR7 {{ 2 * kw * ic }} ;;
next_{{ chunk }}:
    {% endif %}
    INC LR5 1 ; ADD LR6 LR6 {{ cr.pitch }} ; INC LR13 1 ; BLT.S LR13 {{ cr.tapy }} ky_{{ chunk }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if chunk == oc - 1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}

{# Valid unit-stride convolution: advance the tap origin during its first
   pixel's products and prime the next tap during its last two pixels. #}
{% macro fast_dot(slot, bank, first=false) %}
    MULT.RC.VV {{ slot }} {{ bank }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR12 {{ full }} ;
{% endmacro %}

{% macro fast_block(chunk) %}
    {% set n = [128, out0_d3 - 128 * chunk] | min %}
    SET LR7 LR2 ; SET LR9 LR4 ; SET LR15 CR0 ;;
    {{ adjust('LR9', 128 * chunk * ic) }}
    LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 {% if n > 3 %}; INC LR15 {{ n - 3 }}{% endif %} ;;
    LD.MULT R1 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; SET LR11 LR9 ;;
    {% for t in range(kh * kw * ic) %}
    {% set slot = 'LR0' if t % 2 == 0 else 'LR8' %}
    {% set nextslot = 'LR8' if t % 2 == 0 else 'LR0' %}
    {% set last = loop.last %}
    {% set across = (t + 1) % (kw * ic) != 0 %}
    {% set row_end = last and chunk == oc - 1 %}
    {% if compact and t < 2 %}
    {{ fast_dot(slot, 'R0', t == 0) }} SET LR12 CR0 ; INC LR9 1 ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} {{ slot }} ; INC LR11 {{ ic }} ;;
compact_pixel_{{ chunk }}_{{ t }}:
    {{ fast_dot(slot, 'R0', t == 0) }} INC LR12 1 ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} {{ slot }} ; INC LR11 {{ ic }} ; BLT.S LR12 LR15 compact_pixel_{{ chunk }}_{{ t }} ;;
    {{ fast_dot(slot, 'R0', t == 0) }} INC LR12 1 ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} {{ slot }} ;;
    {{ fast_dot(slot, 'R0', t == 0) }} INC LR12 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} {{ nextslot }} ;;
    LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ; SET LR11 LR9 ;;
    LD.MULT R1 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    {% else %}
    {{ fast_dot(slot, 'R0', t == 0) }} SET LR12 CR0 {% if not last %}; {{ 'INC LR9 1' if across else 'ADD LR9 LR9 ' ~ cr.pitch }}{% endif %} ;;
    {{ fast_dot(slot, 'R1') }} LD.MULT.CYCLIC LR11 {{ cr.in0 }} {{ slot }} ; INC LR11 {{ ic }} {% if not last and not across and kw * ic > 1 %}; DEC LR9 {{ kw * ic - 1 }}{% endif %} ;;
    {% if n > 3 %}
fast_pixel_{{ chunk }}_{{ t }}:
    {{ fast_dot(slot, 'R0', t == 0) }} INC LR12 1 ;;
    {{ fast_dot(slot, 'R1') }} LD.MULT.CYCLIC LR11 {{ cr.in0 }} {{ slot }} ; INC LR11 {{ ic }} ; BLT.S LR12 LR15 fast_pixel_{{ chunk }}_{{ t }} ;;
    {% endif %}
    {{ fast_dot(slot, 'R0', t == 0) }} INC LR12 1 {% if not last %}; LD.MULT.CYCLIC LR9 {{ cr.in0 }} {{ nextslot }}{% endif %} ;;
    {{ fast_dot(slot, 'R1') }} LD.MULT.CYCLIC LR11 {{ cr.in0 }} {{ slot }} ; INC LR11 {{ ic }} {% if row_end %}; ADD LR4 LR4 {{ cr.pitch }}{% endif %} ;;
    {{ fast_dot(slot, 'R0', t == 0) }} INC LR12 1 {% if not last %}; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1{% endif %} ;;
    {{ fast_dot(slot, 'R1') }} {% if not last %}LD.MULT R1 LR7 {{ cr.weights }} ; INC LR7 1 ; SET LR11 LR9{% endif %} ;;
    {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if chunk == oc - 1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if chunk == oc - 1 %}; INC LR3 1 ; BLT.S LR3 {{ cr.yend }} row{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
    {% if fast %}SET LR8 CR0 ;; INC LR8 128 ;;{% endif %}
channel:
    SET LR3 CR0 ; SET LR4 CR0 ;;
    {% if fast %}INC LR2 1 ;;{% endif %}
    {% if padding %}
    DEC LR3 {{ padding }} ;;
    {{ adjust('LR4', -padding * in0_d3 * ic) }}
    {% endif %}
row:
    {% for chunk in range(oc) %}{% if fast %}{{ fast_block(chunk) }}{% else %}{{ block(chunk) }}{% endif %}{% endfor %}
    {% if fast %}
    {% elif stride * in0_d3 * ic > 255 %}
    {{ adjust('LR4', stride * in0_d3 * ic) }}
    INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.yend }} row ;;
    {% else %}
    INC LR3 {{ stride }} ; INC LR4 {{ stride * in0_d3 * ic }} ; BLT.S LR3 {{ cr.yend }} row ;;
    {% endif %}
    ADD LR2 LR2 {{ cr.ciend }} ;;
    {% if fast %}DEC LR2 1 ;;{% endif %}
    BLT.S LR2 {{ cr.wr }} channel ;;
    HALT ;;
