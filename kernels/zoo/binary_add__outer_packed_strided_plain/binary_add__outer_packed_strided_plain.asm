{# Gather one channel per word from the packed backing rows. The next
   channel is loaded ahead, and the last gather preloads the addend. #}
{% macro gather(load, branch='') %}
    INC LR3 1 ; ADD LR1 LR1 {{ cr.steps }}.L ; MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; {{ load }} {{ branch }} ;;
{% endmacro %}
{% macro add_row(mask, count, limit, label) %}
    SET LR3 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR3 1 ;;
{% if count <= 32 %}
{% for i in range(count - 1) %}
    {{ gather('LD.MULT R0 LR1 ' ~ cr.in0) }}
{% endfor %}
{% else %}
{{ label }}_gather:
    {{ gather('LD.MULT R0 LR1 ' ~ cr.in0, '; BLT.S LR3 ' ~ limit ~ ' ' ~ label ~ '_gather') }}
{% endif %}
    {{ gather('LD.MULT R1 LR5 ' ~ cr.in1) }}
    MULT.VE LR7 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR15 LR5 ; INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 {% if label == 'full' %}; DEC LR4 1 ; BLT.S CR0 LR4 full_chunk{% endif %} ;;
{% endmacro %}

    INC LR7 128 ; SET LR6 {{ cr.spatial }}.L ; SET LR11 {{ cr.slot_batch }}.H ;;
{# Invert the patches view: s = patch * batches + batch. Visit s in
   backing order, advancing batch first in the channel-major output. #}
height:
    SET LR8 CR0 ; SET LR2 LR14 ; SET LR10 {{ cr.spatial }}.H ;;
group:
    SET LR9 {{ cr.slot_batch }}.L ;;
pixel:
    SET LR1 LR8 {% if out0_d2 > 128 %}; SET LR4 {{ cr.chunk_info }}.L{% endif %} ;;
{% if out0_d2 > 128 %}
full_chunk:
    {{ add_row(cr.full, 128, cr.limits ~ '.L', 'full') }}
{% endif %}
    {{ add_row(cr.tail, (out0_d2 - 1) % 128 + 1, cr.limits ~ '.H', 'tail') }}
    BEQ LR11 CR0 next_patch ; DEC LR11 1 ; ADD LR5 LR5 LR13 ;;
    B advance ;;
next_patch:
    SET LR11 {{ cr.slot_batch }}.H ; ADD LR12 LR12 {{ cr.chunk_info }}.H ;;
    SET LR5 LR12 ;;
advance:
    BEQ LR10 CR0 next_height ; DEC LR10 1 ;;
    DEC LR9 1 ; ADD LR2 LR2 {{ cr.steps }}.H ; BLT.S CR0 LR9 pixel ;;
    INC LR8 1 ; SET LR2 LR14 ; B group ;;
next_height:
    INC LR14 1 ; DEC LR6 1 ; BLT.S CR0 LR6 height ;;
    HALT ;;
