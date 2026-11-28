{% macro mac() %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; DEC LR5 1 ; DEC LR8 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR7 CR0 ;;
    INC LR7 {{ k // 64 }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ; INC LR2 1 ;;
    DEC LR3 1 ;;
{% for i in range(32) %}{{ mac() }}{{ mac() }}{% endfor %}
    DEC LR7 1 ; BNE LR7 CR1 chunk ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR5 ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.res }} LR5 ; DEC LR6 1 ; DEC LR4 1 ; BNE LR6 CR1 tile ;;
    SET LR8 LR2 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
{# transpose temporary rows into the required output layout #}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 {{ cr.n }} ; SET LR6 CR0 ; SET LR1 CR0 ;;
    INC LR6 127 ;;
out_channel:
    SET LR14 CR0 ; SET LR15 CR0 ;;
out_block:
{% macro transpose(label, base) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 LR14 ;;
    ADD LR4 LR4 LR12 ; SET LR5 CR1 ;;
    LD.MULT R0 LR4 {{ base }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR4 {{ base }} ; ADD LR4 LR4 {{ cr.tiles }} ;;
{{ label }}:
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR4 {{ base }} ; ADD LR4 LR4 {{ cr.tiles }} ; ADDBI LRD2 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.block_last }} {{ label }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ;;
{% endmacro %}
    {{ transpose('transpose_high', cr.tmp) }}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    {{ transpose('transpose_low', cr.res) }}
    LD.MULT.CYCLIC LR11 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; ADD LR14 LR14 {{ cr.block_step }} ; INC LR15 1 ; BLT.S LR15 {{ cr.blocks }} out_block ;;
    INC LR10 1 ; DEC LR13 1 ; BEQ LR10 LR6 next_tile ;;
    BNE LR13 CR0 out_channel ;;
    HALT ;;
next_tile:
    SET LR10 CR0 ; INC LR12 1 ; BNE LR13 CR0 out_channel ;;
    HALT ;;
