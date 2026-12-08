    SET LR0 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    DEC LR3 1 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
pixel:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    DEC LR8 1 ;;
block:
    SET LR2 LR11 ; SET LR7 {{ cr.k }} ; SET LR13 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
{% if k <= 32 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR13 1 ;;
{% for channel in range(k) %}
{% if k <= 16 %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ; INC LR13 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
{% else %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ; INC LR13 1 ;;
{% endif %}
{% endfor %}
{% else %}
dot:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR7 1 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    INC LR13 1 ;;
    BLT.S LR13 LR14 continue ;;
    SET LR13 CR0 ; INC LR2 1 ;;
continue:
    BNE LR7 CR0 dot ;;
{% endif %}
    BLT.S LR6 {{ cr.last }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    ADD LR11 LR11 {{ cr.chunks }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.pixels }} pixel ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; DEC LR8 1 ; B block ;;
