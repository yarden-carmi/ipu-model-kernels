{% macro add_row(tl) %}
    MULT.VE LR0 CR1 0 LR0 {{ tl }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ tl }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tl }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endmacro %}

    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR6 CR0 ;;
outer:
{% for r in range((out0_d2 + 127) // 128) %}{% if loop.last %}{{ add_row(cr.tail_last) }}{% else %}{{ add_row(cr.tail) }}{% endif %}{% endfor %}
    INC LR6 1 ; BLT.S LR6 {{ cr.ngroup_m1 }} outer ;;
    HALT ;;
