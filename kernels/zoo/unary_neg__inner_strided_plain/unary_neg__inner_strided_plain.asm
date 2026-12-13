{% macro move(coef, advance=true, init_hi=none) %}
    MULT.RC.VE LR9 {{ coef }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if advance %}; ADDBI LRD4 8 ; ADDBI LRD6 8 {% endif %}{% if init_hi %}; SET LR7 {{ init_hi }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR1 CR0 ;;
    SET LR14 CR0 ;;
    INC LR9 128 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    INC LR1 2 ;;
head:
    SET LR2 LR1 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR14 LR8 ;;
row:
    BEQ LR8 CR0 first_head ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR9 ; SET LR4 {{ cr.src_lo }} ; SET LR5 {{ cr.src_hi }} ; SET LR6 LR12 ; B neg_part ;;
first_head:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR9 ; SET LR4 LR12 ; SET LR5 LR13 ; SET LR6 LR12 ;;
neg_part:
    ADDBI LRD4 32 ;;
    {{ move(cr.neg, false, 'LR13') }}
    {% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    SET LR7 LR13 ; BEQ LR8 CR0 first_positive ;;
    SET LR4 {{ cr.src_lo }} ; SET LR5 {{ cr.src_hi }} ; SET LR6 LR12 ; B positive_part ;;
first_positive:
    SET LR4 LR12 ; SET LR5 LR13 ; SET LR6 LR12 ;;
positive_part:
    ADDBI LRD6 32 ;;
    {{ move('CR1', false) }}
    {% for i in range(3) %}{{ move('CR1') }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.out0 }} LR3 ; INC LR2 {{ (in0_d2 + 127) // 128 }} ; INC LR10 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.out0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.out0 }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR14 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR11 1 ; INC LR14 2 ; ADD LR15 LR3 {{ cr.rows }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; INC LR3 1 ; BLT.S LR10 {{ cr.rows }} row ;;
    ADD LR3 LR3 {{ cr.rows }} ;;
    INC LR8 1 ; BLT.S LR8 {{ cr.heads }} head ;;
    HALT ;;
