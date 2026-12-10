{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% set fast = k == 2 and stride == 2 and padding == 0 %}
{% set pipelined = fast and in0_d3 <= 128 and out0_d3 >= 3 %}

{# Reduce one horizontal pair per word. Slot 1 of the mask selects
   lanes 9–10 of windows starting at group offsets -1, +1 and +3.
   Prefetch into the other cyclic slot and store with the last max. #}
{% macro narrow_pass(first, prefetch, repeat) %}
    {% set base = 'LR8' if first else 'LR9' %}
    {% set next_base = 'LR9' if first else 'LR8' %}
    {% for group in range((out0_d3 + 7) // 8) %}
    {% for x in range([8, out0_d3 - group * 8] | min) %}
        {% set col = group * 8 + x %}
        {% set last = col == out0_d3 - 1 %}
        {% set ds = (cr.one ~ '.H') if x == 2 else (cr.pair ~ '.H') if x == 3 else (cr.full ~ '.L') if x in [4, 5, 6] else (cr.pair ~ '.L') %}
        {% if x in [4, 5, 6] %}
    MULT.RC.VE LR4 CR1 1 LR8 {{ ds }} {{ q }}
        {% else %}
    MULT.RC.VE {{ 'LR12' if x in [2, 3] else 'LR4' }} CR1 0 {{ 'LR5' if x == 2 else 'LR3' if x == 3 else 'LR8' }} {{ ds }} {{ q }}
        {% endif %}
    ; AGG.MAX{{ '.FIRST' if first else '' }} LR14 {{ ds }}
        {% if col == 0 %}
    ; SET LR4 {{ base }} ; SET LR14 CR0 ; ADD LR12 {{ base }} LR3
        {% else %}
    ; {{ 'DEC LR4 7' if x == 3 else 'INC LR4 11' if x == 7 else 'INC LR4 2' }} ; INC LR14 1
        {% endif %}
        {% if col == 1 and prefetch %}
    ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} {{ next_base }}
        {% elif x == 7 and not last %}
    ; INC LR12 16
        {% endif %}
        {% if col == 2 and repeat %}; INC LR2 1{% endif %}
        {% if not first and last %}
    ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1
            {% if repeat %}; BLT.S LR2 {{ cr.narrow_limit }} narrow_y{% endif %}
        {% endif %}
    ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

{# The window at offset 3 can also reach pairs (4,5) and (6,7):
   mask its leading one or three lanes to -inf, then reduce the prefix. #}
{% macro fast_pairs(count, first) %}
    {% for x in range(count) %}
        {% set maxop = 'AGG.MAX.FIRST' if first else 'AGG.MAX' %}
        {% if x in [0, 1, 7] %}
    MULT.RC.VE LR4 CR1 0 LR8 {{ cr.pair }}.L {{ q }} ; {{ maxop }} LR14 {{ cr.pair }}.L ; INC LR14 1 ; INC LR4 2 {% if x == 7 %}; INC LR12 16{% endif %} ;;
        {% elif x in [2, 3] %}
            {% set ds = (cr.one if x == 2 else cr.pair) ~ '.H' %}
    MULT.RC.VE LR12 CR1 0 {{ 'LR5' if x == 2 else 'LR3' }} {{ ds }} {{ q }} ; {{ maxop }} LR14 {{ ds }} ; INC LR14 1 ; INC LR4 2 ;;
        {% else %}
    MULT.EE LR4 CR1 0 LR8 {{ cr.one }}.L {{ q }} ; {{ maxop }} LR14 {{ cr.one }}.L ; INC LR14 1 ; INC LR4 2 ;;
    MULT.EE LR6 CR1 0 LR8 {{ cr.one }}.L {{ q }} ; AGG.MAX LR14 {{ cr.one }}.L ; ADD LR6 LR4 CR1 ;;
        {% endif %}
    {% endfor %}
{% endmacro %}

{% macro fast_row(first) %}
    {% set segments = (in0_d3 + 127) // 128 %}
    {% set groups = out0_d3 // 8 %}
    {% set tail = out0_d3 % 8 %}
    ADD LR7 LR0 LR2 ; SET LR14 CR0 ; SET LR4 CR0 ;;
    {% if segments == 2 %}ADD LR7 LR7 LR2 ;;{% endif %}
    {% if not first %}INC LR7 {{ segments }} ;;{% endif %}
    DEC LR14 1 ; DEC LR4 2 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR8 ; SET LR12 LR3 ; SET LR5 CR1 ;;
    {% if segments == 2 %}
    INC LR7 1 ; LD.MULT R1 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR9 ;;
    {% endif %}
    {% for group in range(groups) %}{{ fast_pairs(8, first) }}{% endfor %}
    {{ fast_pairs(tail, first) }}
{% endmacro %}
{% macro load_row() %}
    SET LR7 LR0 ;;
    {% for s in range((in0_d3 + 127) // 128) %}ADD LR7 LR7 LR5 ;;{% endfor %}
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {% if in0_d3 > 128 %}INC LR7 1 ; LD.MULT R1 LR7 {{ cr.in0 }} ;;{% endif %}
{% endmacro %}

{# Clip edge taps before rendering. Interior iterations contain only
   tap words: address updates and the back edge share their slots. #}
{% macro columns(id, begin, count, taps, first) %}
    {% set base = begin - stride %}
    SET LR4 CR0 {% if count > 1 %}; SET LR3 CR0{% endif %} ;;
    {% if base or count > 1 %}
        {% if base > 0 %}INC LR4 {{ base }}{% elif base < 0 %}DEC LR4 {{ -base }}{% endif %}{% if base and count > 1 %} ; {% endif %}{% if count > 1 %}DEC LR3 {{ count - 1 }}{% endif %} ;;
    {% endif %}
{{ id }}:
    {% for tap in range(taps) %}
    MULT.EE {{ 'LR4' if tap == 0 else 'LR6' }} CR1 0 LR8 {{ cr.one }}.L {{ q }} ; AGG.MAX{% if first and tap == 0 %}.FIRST{% endif %} LR14 {{ cr.one }}.L
    {% if tap == 0 %}; INC LR14 1 ; INC LR4 {{ stride }}{% endif %}
    {% if tap == 1 %}; ADD LR6 LR4 CR1{% elif tap > 1 %}; INC LR6 1{% endif %}
    {% if loop.last and count > 1 %}; INC LR3 1 ; BLT.S LR3 CR0 {{ id }}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro row(id, start, end, first) %}
    {{ load_row() }}
    SET LR14 CR0 ;;
    DEC LR14 1 ;;
    {% set lo = [end, [start, (padding + stride - 1) // stride] | max] | min %}
    {% set hi = [lo, [end, (w + padding - k) // stride + 1] | min] | max %}
    {% for x in range(start, lo) %}
        {% set a = [0, x * stride - padding] | max %}
        {% set b = [w, x * stride - padding + k] | min %}
        {{ columns(id ~ '_left_' ~ x, a, 1, b - a, first) }}
    {% endfor %}
    {% if hi > lo %}{{ columns(id ~ '_body', lo * stride - padding, hi - lo, k, first) }}{% endif %}
    {% for x in range(hi, end) %}
        {% set a = [0, x * stride - padding] | max %}
        {% set b = [w, x * stride - padding + k] | min %}
        {{ columns(id ~ '_right_' ~ x, a, 1, b - a, first) }}
    {% endfor %}
{% endmacro %}

{% macro pixels(id, start, end) %}
    SET LR5 LR2 ; ADD LR9 LR2 {{ cr.mask_prefix }} ;;
    {% if padding %}
    BGE.S LR5 CR0 {{ id }}_first ;;
    SET LR5 CR0 ;;
{{ id }}_first:
    {% endif %}
    {{ row(id ~ '_first', start, end, true) }}
{{ id }}_next:
    INC LR5 1 ;;
    BGE.S LR5 LR9 {{ id }}_done ;;
    BGE.S LR5 {{ cr.mask_base }} {{ id }}_done ;;
    {{ row(id ~ '_more', start, end, false) }}
    BEQ CR0 CR0 {{ id }}_next ;;
{{ id }}_done:
{% endmacro %}

{% if pipelined %}
    {# Build two masks once, without a folded tensor. Clamp a masked
       +inf to 6, then multiply by the three mask scalars. At scale 4,
       signed e1 rounds the products to byte codes 0, 31 and 6.
       Slot 0 passes the first five lanes; slot 1 passes lanes 9–10. #}
    SET LR8 CR0 ; SET LR5 CR1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR8 CR0 0 LR5 {{ cr.one }}.L {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ cr.one }}.L {{ cr.full }}.H {{ cr.out0 }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.out0 }} ; SET LR5 CR0 ;;
    MULT.EE LR5 {{ cr.mask_base }} 0 LR8 {{ cr.one }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ;;
    MULT.EE LR5 {{ cr.mask_prefix }} 0 LR8 {{ cr.one }}.L {{ cr.full }}.H ; AGG.MAX.FIRST LR8 {{ cr.one }}.L ; SET LR7 CR0 ;;
    MULT.EE LR5 {{ cr.mask_pair }} 0 LR8 {{ cr.one }}.L {{ cr.full }}.H ; AGG.MAX.FIRST LR7 {{ cr.one }}.L ; INC LR7 17 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.out0 }} LR8 ;;
    LD.MASK LR8 {{ cr.out0 }} ;;
    SET LR10 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR3 CR0 ;;
    INC LR9 128 ; INC LR3 3 ; SET LR5 CR1 ;;
    DEC LR1 1 ;;
narrow_batch:
    SET LR0 LR10 ; SET LR13 CR0 ;;
narrow_channel:
    SET LR7 LR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR8 ;;
    {% if out0_d2 > 1 %}
narrow_y:
    {{ narrow_pass(true, true, false) }}
    {{ narrow_pass(false, true, true) }}
    {% endif %}
    {{ narrow_pass(true, true, false) }}
    {{ narrow_pass(false, false, false) }}
    ADD LR0 LR0 {{ cr.batch_step }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.channels }} narrow_channel ;;
    SET LR10 LR0 ; INC LR15 1 ;;
    BLT.S LR15 LR11 narrow_batch ;;
    HALT ;;
{% else %}
    SET LR10 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    SET LR8 CR0 ;;
    {% if fast %}SET LR3 CR0 ;; INC LR3 3 ;;{% endif %}
    {% if fast and in0_d3 > 128 %}SET LR9 CR0 ;; INC LR9 128 ;;{% endif %}
batch:
    SET LR0 LR10 ; SET LR13 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR14 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
output_y:
{% if fast %}
    {{ fast_row(true) }}
    {{ fast_row(false) }}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1 ; INC LR2 {{ stride }} ;;
{% else %}
{% for block in range((out0_d3 + 127) // 128) %}
    {{ pixels('p' ~ block, block * 128, [out0_d3, (block + 1) * 128] | min) }}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tail if (block + 1) * 128 >= out0_d3 else cr.full }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
{% endif %}
    {% if not fast %}INC LR2 {{ stride }} ;;{% endif %}
    {% if fast %}INC LR1 1 ; {% endif %}BLT.S LR2 {{ cr.mask_pair }} output_y ;;
    ADD LR0 LR0 {{ cr.batch_step }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.channels }} channel ;;
    SET LR10 LR0 ; INC LR15 1 ;;
    BLT.S LR15 LR11 batch ;;
    HALT ;;
{% endif %}
