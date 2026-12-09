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
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ; INC LR13 1 ;;
{% if k <= 16 %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
{% endif %}
{% endfor %}
{% else %}
{% for chunk in range((k + 127) // 128) %}
    SET LR13 CR0 ; SET LR9 CR0 ;;
{% if k - chunk * 128 == 1 %}
    DEC LR9 1 ; DEC LR13 1 ;;
{% else %}
    INC LR9 {{ [128, k - chunk * 128] | min - 2 }} ; DEC LR13 1 ;;
{% endif %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
dot_{{ chunk }}:
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ; INC LR13 1 ; BLT.S LR13 LR9 dot_{{ chunk }} ;;
{% if not loop.last %}
    INC LR2 1 ;;
{% endif %}
{% endfor %}
{% endif %}
    BLT.S LR6 {{ cr.last }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    ADD LR11 LR11 {{ cr.chunks }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.pixels }} pixel ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; DEC LR8 1 ; B block ;;
