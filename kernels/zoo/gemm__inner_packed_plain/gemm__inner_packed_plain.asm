{# Broadcast each spatial input element against output-channel weights. #}
{% macro loadw() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% set packed = n <= 64 and k >= 2 and k % 2 == 0 %}
{% set single_pairs = 20 if n == 64 and k == 64 and in0_d3 > 384 else 0 %}
{# Two unsplit channel vectors share one weight row. #}
{% macro single_pair() %}
    {{ mac('LR1') }} ; LD.MULT R1 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.channel_stride }} ;;
    MULT.RC.VE LR2 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.channel_stride }} ;;
    {{ loadw() }} ;;
{% endmacro %}
{# Both weight digits share one row. The high multiply prefetches the next
   input channel into the other Ra bank; the low multiply prefetches weights. #}
{% macro packed_pair(scalar, next_bank, last=false) %}
    {{ mac(scalar) }}{% if not last %} ; LD.MULT {{ next_bank }} LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.channel_stride }}{% endif %} ;;
    MULT.RC.VE LR2 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if not last %} ; {{ loadw() }}{% endif %}{{ caller() }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    DEC LR5 1 ;;
{% if packed %}
    SET LR2 CR0 ;;
    INC LR2 64 ;; {# Start the low-digit window at the second half-row. #}
{% endif %}
batch:
    SET LR13 LR15 ; SET LR6 LR15 ; SET LR7 CR0 ;;
    SET LR9 CR0 ; SET LR14 CR0 ;;
yloop:
    SET LR8 CR0 ;;
xloop:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR3 LR6 ; SET LR12 {{ cr.k }} ; SET LR1 LR7 ;;
{% if packed %}
    ADD LR11 LR7 {{ cr.pitch }} ; SUB LR3 LR3 {{ cr.channel_stride }} ;;
    {{ loadw() }} ;;
    {{ mac('CR1', true) }} ; {{ loadw() }} ;;
    {{ mac('CR1') }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.channel_stride }} ;;
    {{ loadw() }} ; SET LR12 {{ cr.tiles }} ;;
{% if k == 64 %}
{% for i in range(single_pairs) %}
    {{ single_pair() }}
{% endfor %}
{% for i in range(31 - single_pairs) %}
    {% call packed_pair('LR1', 'R1') %}{% endcall %}
    {% call packed_pair('LR11', 'R0') %}{% endcall %}
{% endfor %}
{% elif k > 2 %}
packed_channel:
    {% call packed_pair('LR1', 'R1') %}{% endcall %}
    {% call packed_pair('LR11', 'R0') %} ; DEC LR12 1 ; BNE LR12 CR1 packed_channel{% endcall %}
{% endif %}
    {% call packed_pair('LR1', 'R1') %}{% endcall %}
    {% call packed_pair('LR11', 'R0', true) %}{% endcall %}
{% else %}
{% if bias %}
    {{ loadw() }} ;;
    {{ mac('CR1', true) }} ; {{ loadw() }} ;;
    {{ mac('CR1') }} ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% if k > 1 %}
    DEC LR12 1 ;;
biased_channel:
    {{ loadw() }} ; ADD LR3 LR3 {{ cr.channel_stride }} ;;
    {{ mac('LR1') }} ; {{ loadw() }} ;;
    {{ mac('LR1') }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; DEC LR12 1 ; BNE LR12 CR1 biased_channel ;;
{% endif %}
    {{ loadw() }} ;;
    {{ mac('LR1') }} ; {{ loadw() }} ;;
    {{ mac('LR1') }} ; B channel_done ;;
{% else %}
    INC LR4 2 ;;
    {{ loadw() }} ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ mac('LR1', true) }} ; {{ loadw() }} ; ADD LR3 LR3 {{ cr.channel_stride }} ;;
    {{ mac('LR1') }} ; DEC LR12 1 ;;
{% if k == 1 %}
    B channel_done ;;
{% endif %}
channel:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ loadw() }} ; ADD LR3 LR3 {{ cr.channel_stride }} ;;
    {{ mac('LR1') }} ; {{ loadw() }} ;;
    {{ mac('LR1') }} ; DEC LR12 1 ; BNE LR12 CR1 channel ;;
{% endif %}
{% endif %}
{% if not packed %}
channel_done:
    DEC LR11 1 ;;
    BEQ LR11 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR7 1 ; INC LR8 1 ;;
    BLT.S LR7 {{ cr.pitch }} lane_ok ;;
    SET LR7 CR0 ; INC LR6 1 ;;
lane_ok:
    BLT.S LR8 {{ cr.packed_width }} xloop ;;
    INC LR9 1 ; INC LR14 1 ;;
    BLT.S LR9 {{ cr.spatial }} next_y ;;
    ADD LR15 LR15 {{ cr.batch_stride }} ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
next_y:
    SET LR1 CR0 ;;
    INC LR1 9 ;;
    BLT.S LR14 LR1 yloop ;;
    SET LR14 CR0 ; INC LR13 {{ (9 * in0_d3 + 127) // 128 }} ;;
    SET LR6 LR13 ; SET LR7 CR0 ; B yloop ;;
