{% macro product() %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    SET LR10 CR0 ; DEC LR6 1 ; DEC LR14 1 ;;
    INC LR10 {{ out0_d0 }} ;;
batch:
    SET LR11 {{ cr.positions }} ;;
position:
    SET LR5 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ (n + 127) // 128 }} ;;
tile:
{% if not bias %}
    INC LR5 2 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% else %}
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endif %}
    SET LR3 LR1 ; SET LR4 CR0 ; SET LR7 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
lane:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; INC LR4 1 ; INC LR7 1 ; BEQ LR7 {{ cr.lastk }} last_lane ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    BLT.S LR4 {{ cr.width }} lane ;;
    SET LR4 CR0 ; INC LR3 1 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; B lane ;;
last_lane:
    DEC LR12 1 ; BEQ LR12 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.out0 }} ; SET LR8 LR1 ; SET LR0 {{ cr.idxlo }} ; SET LR1 {{ cr.idxhi }} ;;
    SET LR2 {{ cr.idxlo }} ; SET LR9 CR0 ;;
    SET LR3 {{ cr.idxhi }} ;;
{% for half in range(2) %}
{% for repeat in range(2) %}
{% for j in range(8) %}
    MULT.VE LR9 CR1 0 LR9 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    ADDBI LRD0 8 ; ADDBI LRD2 8 ;;
{% endfor %}
{% if repeat == 0 %}
    ADDBI LRD0 -64 ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR14 ; INC LR14 1 ;;
{% if half == 0 %}
    SET LR2 {{ cr.idxlo }} ; SET LR3 {{ cr.idxhi }} ;;
{% endif %}
{% endfor %}
    SET LR0 CR0 ; SET LR1 LR8 ;;
    INC LR1 {{ (in0_d2 + 127) // 128 }} ;;
    DEC LR11 1 ; BNE LR11 CR1 position ;;
    DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
