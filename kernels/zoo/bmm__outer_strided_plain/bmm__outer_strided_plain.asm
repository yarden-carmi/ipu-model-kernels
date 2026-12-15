    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR11 127 ; SET LR12 CR0 ;;
    INC LR12 125 ;;
batch:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR10 ;;
    ADD LR4 LR0 LR14 ; SET LR5 CR0 ;;
    INC LR5 128 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR5 ;;
    SET LR6 {{ cr.src0 }} ; SET LR7 {{ cr.src1 }} ;;
    ADD LR8 LR6 LR6 ; ADD LR9 LR7 LR7 ;;
    {% for i in range((in0_d3 + 7) // 8) %}
    MULT.RC.VE LR10 CR1 0 LR10 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 {% if not loop.first %}; ADDBI LRD6 8 ; ADDBI LRD8 16{% endif %} ;;
    {% endfor %}
    SET LR6 {{ cr.src0 }} ; SET LR7 {{ cr.src1 }} ;;
    ADD LR8 LR6 LR6 ; ADD LR9 LR7 LR7 ;;
    ADDBI LRD8 1 ;;
    {% for i in range((in0_d3 + 7) // 8) %}
    MULT.RC.VE LR5 CR1 0 LR10 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 {% if not loop.first %}; ADDBI LRD6 8 ; ADDBI LRD8 16{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.ktail }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR10 ;;
    LD.MULT.CYCLIC LR10 {{ cr.packed }} LR10 ; SET LR4 CR0 ; SET LR5 LR1 ;;
tile:
    SET LR6 CR0 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    DEC LR6 1 ;;
fastcolumn:
    MULT.RC.VV LR10 R0 0 LR10 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.ktail }}.L ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ; INC LR5 1 ; BLT.S LR6 LR12 fastcolumn ;;
    MULT.RC.VV LR10 R0 0 LR10 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.ktail }}.L ; INC LR6 1 ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.tiles }} tile ;;
    INC LR0 1 ; ADD LR1 LR1 LR15 ; INC LR2 1 ; BLT.S LR2 {{ cr.totalbatch }} batch ;;
    HALT ;;
