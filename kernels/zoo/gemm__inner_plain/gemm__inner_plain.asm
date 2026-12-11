{% set ds = cr.full ~ '.L' %}
{% macro weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro mac(lane) %}MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR7 {{ cr.minusone }} ;;
    SET LR12 {{ cr.last }} ; SET LR13 {{ cr.penultimate }} ; SET LR14 {{ cr.minusone }} ;;
    SET LR15 {{ cr.minusone }} ; SET LR10 {{ cr.last }} ;;
    INC LR10 1 ;;
    ADD LR1 LR10 LR12 ; ADD LR2 LR10 LR13 ;;
row:
    {# Keep the first K chunk in R1 across all output panels. #}
    INC LR7 1 ; LD.MULT R1 LR7 {{ cr.in0 }} ; SET LR4 {{ cr.minusone }} ; SET LR11 {{ cr.tiles }} ;;
panel:
    {{ weight() }} ; SET LR6 LR7 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ weight() }} ; SUB LR3 LR10 CR1 ;;
{% for chunk in range(s0_k // 128) %}
{% if not loop.first %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 LR14 ;;
{% endif %}
lane_{{ chunk }}:
    {{ mac('LR3') }} ; {{ weight() }} ; INC LR3 1 ; BLT.S LR3 {{ 'LR2' if loop.first else 'LR13' }} lane_{{ chunk }} ;;
    {{ mac('LR1' if loop.first else 'LR12') }}{% if not loop.last %} ; {{ weight() }}{% else %} ; INC LR15 1 ; LD.MULT R0 LR15 {{ cr.in1 }}{% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR15 {{ cr.c }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_c }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR11 1 ; BNE LR11 CR1 panel ;;
    SET LR7 LR6 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
