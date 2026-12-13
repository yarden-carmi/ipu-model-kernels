{% macro move(coef, advance=true, init_hi=none) %}
    MULT.RC.VE LR9 {{ coef }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if advance %}; ADDBI LRD4 8 ; ADDBI LRD6 8 {% endif %}{% if init_hi %}; SET LR7 {{ init_hi }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR1 CR0 ;;
    INC LR9 128 ; SET LR3 CR0 ; SET LR8 CR0 ;;
head:
    SET LR2 LR1 ; SET LR10 CR0 ;;
row:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR9 ; SET LR4 {{ cr.src_lo }} ; SET LR5 {{ cr.src_hi }} ; SET LR6 LR12 ;;
    {{ move(cr.neg, false, 'LR13') }}
    {% for i in range(7) %}{{ move(cr.neg) }}{% endfor %}
    SET LR4 LR12 ; SET LR5 LR13 ; SET LR6 {{ cr.src_lo }} ;;
    {{ move('CR1', false, cr.src_hi) }}
    {% for i in range(7) %}{{ move('CR1') }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR2 LR2 {{ cr.stride }} ; INC LR10 1 ;;
    INC LR3 1 ; BLT.S LR10 {{ cr.rows }} row ;;
    INC LR1 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.heads }} head ;;
    HALT ;;
