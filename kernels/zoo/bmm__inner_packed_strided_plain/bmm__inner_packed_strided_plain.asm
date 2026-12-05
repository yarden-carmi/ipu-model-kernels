    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR12 {{ cr.in0_d0 }} ; SET LR15 CR0 ;;
group:
    SET LR11 {{ cr.counts }}.H ;;
head:
    SET LR4 LR2 ; SET LR5 {{ cr.km }}.H ; SET LR10 CR0 ;;
row:
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR9 LR1 ; SET LR8 {{ cr.km }}.L ; SET LR7 LR10 ;;
    INC LR4 1 ;;
    LD.MULT R1 LR4 {{ cr.in0 }} ; SUB LR9 LR9 {{ cr.steps }}.H ;;
    DEC LR4 1 ;;
{% macro tile(i, last) %}
    {% if i %} SET LR9 LR1 ; SET LR8 {{ cr.km }}.L ; SET LR7 LR10 ;; {% endif %}
    {% if i %} INC LR9 {{ i }} ;; {% endif %}
    {% if i %} SUB LR9 LR9 {{ cr.steps }}.H ;; {% endif %}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.steps }}.H ; DEC LR7 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.steps }}.H ; INC LR7 1 ; DEC LR8 1 ;;
reduce_{{ i }}:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.steps }}.H ; INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR1 reduce_{{ i }} ;;
    {% if last %}
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; ADD LR4 LR4 {{ cr.steps }}.L ; DEC LR5 1 ; BEQ LR5 CR1 next_head ;;
    {% else %}
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    {% endif %}
{% endmacro %}
{% for i in range((n+127)//128) %}{{ tile(i, i == (n+127)//128-1) }}{% endfor %}
    ADD LR7 LR15 LR13 ;;
    BLT.S LR4 LR7 row ;;
    SUB LR4 LR4 LR13 ; ADD LR10 LR10 {{ cr.km }}.L ; B row ;;
next_head:
    ADD LR1 LR1 {{ cr.headstep }} ; DEC LR11 1 ; INC LR2 2 ; BEQ LR11 CR1 next_group ;;
    B head ;;
next_group:
    ADD LR1 LR1 LR14 ; ADD LR2 LR15 LR13 ; DEC LR12 1 ; BNE LR12 CR1 more_group ;;
    HALT ;;
more_group:
    SET LR15 LR2 ; B group ;;
