{% macro mac(last) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 {% if not last %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.blocks }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR11 {{ cr.widths }} ; DEC LR10 1 ;;
width:
    SET LR12 {{ cr.n }} ; SET LR14 CR0 ;;
    DEC LR14 1 ;;
channel:
    LD.MULT R1 LR14 {{ cr.w }} ; INC LR14 1 ;;
    LD.MULT R0 LR14 {{ cr.w }} ; INC LR14 1 ; SET LR9 CR0 ;;
block:
    ADD LR2 LR8 LR9 ; SET LR3 CR0 ; SET LR4 {{ cr.biasidx }} ;;
    DEC LR2 1 ; DEC LR3 1 ;;
    MULT.VE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.blocks }} ;;
{% for group in range((k + 31) // 32) %}
{% for j in range([32, k - group * 32] | min) %}
    {{ mac(group * 32 + j == k - 1) }}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    DEC LR12 1 ; BNE LR12 CR1 channel ;;
    ADD LR8 LR8 {{ cr.widthstride }} ; DEC LR11 1 ; BNE LR11 CR1 width ;;
    HALT ;;
