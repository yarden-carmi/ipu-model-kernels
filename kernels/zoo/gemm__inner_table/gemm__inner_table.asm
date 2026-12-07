    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
{% for i in range(5) %}
    {% if i %}INC LR10 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR10 ;;
{% endfor %}
    SET LR10 CR0 ;;
row:
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR7 LR15 ;;
    DEC LR5 1 ; DEC LR8 1 ;;
    SUB LR4 LR10 CR1 ;;
    LD.MULT R1 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
tile:
    SUB LR4 LR10 CR1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR6 CR0 ;;
    INC LR6 253 ;;
{% for block in range(k // 128) %}
{% if loop.first %}
    INC LR4 1 ; SET LR3 CR0 ;;
    INC LR3 127 ;;
{% else %}
{% if loop.index == 2 %}
    SET LR6 CR0 ;;
    INC LR6 125 ;;
{% endif %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% endif %}
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
tap_{{ block }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; BLT.S LR3 LR6 tap_{{ block }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
{% endfor %}
    SET LR9 CR0 ; SET LR14 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_tmp }}.L {{ cr.tmp }} LR9 ;;
    ACTIVATE.QUANTIZE relu {{ cr.full_ds }}.L {{ cr.qf_tmp }}.L {{ cr.tmp }} LR14 ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ; SET LR2 CR0 ;;
    INC LR2 3 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_tmp }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_tmp }}.L {{ cr.tmp }} LR2 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_tmp }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    INC LR14 1 ; ACTIVATE.QUANTIZE generic {{ cr.full_ds }}.L {{ cr.qf_tmp }}.L {{ cr.tmp }} LR14 ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_tmp }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_tmp }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_tmp }}.L ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    BEQ LR7 CR1 last ;;
    ACTIVATE.QUANTIZE generic {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; DEC LR7 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE generic {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; ADD LR10 LR10 {{ cr.chunks }} ; DEC LR12 1 ; BNE LR12 CR1 row ;;
    HALT ;;
