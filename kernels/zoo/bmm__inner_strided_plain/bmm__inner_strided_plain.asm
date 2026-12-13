{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR10 {{ lr.limit }} ; DEC LR2 1 ;;
head:
    SET LR7 CR0 ; SET LR8 LR4 ;;
row:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR11 LR1 ; SET LR6 LR5 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; DEC LR6 1 ;;
{% if s0_k > 1 %}
    {{ mac(true) }} ; INC LR11 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; SET LR9 CR1 ;;
{% if s0_k > 2 %}
inner:
    {{ mac() }} ; INC LR11 1 ; INC LR6 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; BLT.S LR9 {{ lr.nlast }} inner ;;
{% endif %}
{% endif %}
    {{ mac(s0_k == 1) }} ; INC LR6 1 ; INC LR2 1 ; LD.MULT R1 LR2 {{ cr.bias }} ;;
    MULT.VE LR10 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_bias }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;
    ADD LR8 LR8 {{ cr.arows }} ; INC LR7 1 ; BLT.S LR7 {{ lr.rowlast }} row ;;
    ADD LR1 LR1 {{ cr.s0_k }} ; INC LR3 1 ; ADD LR5 LR5 {{ cr.s0_k }} ;;
    BEQ LR3 {{ lr.groups }} finish ;;
    BLT.S LR5 {{ lr.limit }} head ;;
    DEC LR5 128 ; INC LR4 1 ; B head ;;
finish:
    HALT ;;
