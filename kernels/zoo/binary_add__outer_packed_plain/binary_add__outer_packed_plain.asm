{# in0[channel][token group][packed token, batch]. Gather directly into
   the channel lanes of the accumulator, then add the contiguous in1 row. #}
{% set act = act_out0 | default('identity') %}
{% macro chunk(label, count, limit, mask, repeat=false) %}
    SET LR2 CR0 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.channel_step }} ;;
    DEC LR2 1 ;;
{% if count > 1 %}
{{ label }}_gather:
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.ones }}.L ; LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.channel_step }} ; INC LR2 1 ; BLT.S LR2 {{ limit }} {{ label }}_gather ;;
{% endif %}
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.ones }}.L ; INC LR2 1 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 {% if repeat %}; INC LR10 1 ; BLT.S LR10 LR11 {{ label }}{% endif %} ;;
{% endmacro %}
    DEC LR3 1 ;;
batch:
    SET LR5 LR6 ; SET LR9 LR7 ; SET LR4 CR0 ;;
token:
    SUB LR1 LR5 {{ cr.channel_step }} ; SET LR10 CR0 ;;
{% set chunks = out0_d2 // 128 %}
{% if chunks <= 32 %}
{% for j in range(chunks) %}
    {{ chunk('full_' ~ j, 128, cr.full_limit, cr.full) }}
{% endfor %}
{% else %}
full:
    {{ chunk('full', 128, cr.full_limit, cr.full, true) }}
{% endif %}
{% if out0_d2 % 128 %}
    {{ chunk('tail', out0_d2 % 128, cr.tail_limit, cr.tail) }}
{% endif %}
    BGE.S LR4 LR15 batch_end ; INC LR4 1 ;;
    SET LR2 LR4 ;;
    INC.MODP2 LR2 CR0 6 ;;
    BZ LR2 group_end ;;
    ADD LR5 LR5 LR13 ; ADD LR9 LR9 LR14 ;;
    BLT.S LR9 {{ cr.lane_width }} token ;;
    INC LR5 1 ; SUB LR9 LR9 {{ cr.lane_width }} ; B token ;;
group_end:
    ADD LR6 LR6 LR12 ; SET LR9 LR7 ;;
    SET LR5 LR6 ; B token ;;
batch_end:
{% if out0_d0 > 1 %}
    BGE.S LR8 {{ cr.batches }} done ; INC LR8 1 ;;
    {# Return to the first token group and advance the batch slot. #}
    SET LR2 {{ cr.channel_step }} ; INC LR7 1 ;;
    SUB LR2 LR2 LR12 ;;
    SUB LR6 LR6 LR2 ;;
    BLT.S LR7 {{ cr.lane_width }} batch ;;
    INC LR6 1 ; SET LR7 CR0 ; B batch ;;
done:
{% endif %}
    HALT ;;
