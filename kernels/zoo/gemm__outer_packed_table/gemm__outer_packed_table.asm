    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{ in0_d0 }} ;;
    DEC LR15 1 ;;
batch:
    SET LR14 {{ cr.m }} ; SET LR1 LR12 ;;
    DEC LR14 1 ;;
pixel:
    INC LR1 1 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    SET LR7 {{ cr.tiles }} ; DEC LR5 1 ;;
    DEC LR7 1 ;;
tile:
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ; SUB LR4 LR2 {{ cr.pitch }} ; SET LR6 {{ cr.k }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR6 1 ; INC LR11 1 ;;
tap:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; BEQ LR6 CR0 last_tap ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR6 1 ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; B tap ;;
last_tap:
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% if k >= 384 %}
    SET LR3 LR13 ; SET LR6 CR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR6 ; INC LR3 1 ;;
{% for i in range(3) %}
    LD.MULT R0 LR6 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR6 ; INC LR6 1 ;;
{% endfor %}
    DEC LR6 1 ; LD.MULT R0 LR6 {{ cr.guard }} ;;
{% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if i < 2 %}; DEC LR6 1 ; LD.MULT R0 LR6 {{ cr.guard }} {% else %}; LD.MULT R0 LR3 {{ cr.b }} ; INC LR6 4 {% endif %};;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR6 ; INC LR3 1 ;;
    LD.MULT R0 LR3 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR6 {{ cr.guard }} ; SET LR4 CR0 ;;
    INC LR4 128 ;;
    MULT.VE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.guard }} LR6 ;;
    SET LR4 LR6 ;;
    DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.guard }} ;;
{% for i in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if i < 3 %}; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.guard }} {% else %}; LD.MULT R0 LR13 {{ cr.b }} {% endif %};;
{% endfor %}
{% else %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% if k >= 384 %}
    INC LR3 1 ;;
    LD.MULT R0 LR3 {{ cr.b }} ;;
    INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR3 {{ cr.b }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.guard }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% endif %}
    BEQ LR7 CR0 last_tile ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR7 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    DEC LR14 1 ; BEQ LR14 CR0 next_batch ;;
    BEQ LR1 LR9 next_chunk ;;
    B pixel ;;
next_chunk:
    SET LR1 LR12 ; INC LR2 1 ; B pixel ;;
next_batch:
    ADD LR2 LR2 LR8 ; DEC LR15 1 ; BNE LR15 CR0 batch ;;
    HALT ;;
