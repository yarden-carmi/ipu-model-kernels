    SET LR0 CR0 ; SET LR1 CR0 ;;
outer:
    SET LR2 CR0 ;;
inner:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ;;
    MULT.RC.VS LR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if in0_d1 % 128 == 0 %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
{% else %}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.chunks }} not_last ;;
    ACTIVATE.QUANTIZE identity {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.rows }} outer ;;
    HALT ;;
not_last:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
{% endif %}
    INC LR0 1 ;;
{% if in0_d1 % 128 == 0 %}
    BLT.S LR0 {{ cr.rows }} inner ;;
{% else %}
    BLT.S LR2 {{ cr.chunks }} inner ;;
{% endif %}
    HALT ;;
