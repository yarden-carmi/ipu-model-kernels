{# Gather alternating packed positions into each output row. #}
{% macro gather(tag, limit, mask, odd, fullchunk=false) %}
    SET LR2 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    DEC LR2 1 {% if fullchunk %}; INC LR3 2{% endif %} ;;
{{ tag }}:
{% if in0_d1 <= 64 %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR11 LR11 {{ cr.stride }} ; INC LR3 {% if fullchunk %}2{% else %}1{% endif %} ; LD.MULT R0 LR11 {{ cr.in0 }} ; BLT.S LR3 {{ limit }} {{ tag }} ;;
{% else %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR11 LR11 {{ cr.stride }} ; ADD LR12 LR12 {{ cr.stride }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR3 {% if fullchunk %}2{% else %}1{% endif %} ; BLT.S LR3 {{ limit }} {{ tag }} ;;
{% endif %}
{% if odd %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR10 CR0 ; SET LR13 CR0 ;;
    SET LR1 CR0 ; SET LR0 CR0 ;;
    INC LR1 128 ; DEC LR4 1 ;;
batch:
    SET LR8 LR10 ; ADD LR9 LR10 {{ cr.slotrow }} ; SET LR5 CR0 ;;
    SET LR6 {{ cr.slotlane }} ; SET LR14 CR0 ;;
channel:
    SET LR11 LR8 ; SET LR12 LR9 ; SET LR7 CR0 ;;
{% if in0_d2 >= 128 %}
chunk:
    {{ gather('full_pair', 'LR1', cr.full, false, true) }}
    INC LR7 1 ; BLT.S LR7 LR15 chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
{% if in0_d2 % 128 >= 2 %}
    {{ gather('tail_pair', cr.pairlimit, cr.tail, in0_d2 % 2) }}
{% else %}
    SET LR2 CR0 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endif %}
{% endif %}
    INC LR5 1 ; INC LR6 1 ; INC LR14 1 ;;
    BLT.S LR5 LR1 no_first_carry ;;
    SET LR5 CR0 ; INC LR8 1 ;;
no_first_carry:
    BLT.S LR6 LR1 no_second_carry ;;
    SET LR6 CR0 ; INC LR9 1 ;;
no_second_carry:
    BLT.S LR14 {{ cr.chlimit }} channel ;;
    ADD LR10 LR10 {{ cr.batchstride }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batchlimit }} batch ;;
    HALT ;;
