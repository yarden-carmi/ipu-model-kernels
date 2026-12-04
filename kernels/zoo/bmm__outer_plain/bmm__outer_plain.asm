    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    SET LR11 CR0 ;;
    INC LR11 127 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    INC LR12 128 ;;
    INC LR12 1 ;;
head:
    SET LR5 CR0 ;;
column:
    SET LR6 CR0 ;;
tile:
    ADD LR7 LR0 LR6 ; ADD LR8 LR1 CR0 ; SET LR9 CR0 ;;
    BEQ {{ cr.k }} LR12 fast_tile ;;
    DEC LR9 1 ;;
    SET LR10 {{ cr.k }} ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; DEC LR10 1 ;;
    BEQ LR10 CR0 only ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; ADD LR7 LR7 {{ cr.mt }} ; INC LR9 1 ; DEC LR10 1 ;;
loop:
    BEQ LR9 LR11 check_last ;;
resume:
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; ADD LR7 LR7 {{ cr.mt }} ; INC LR9 1 ; DEC LR10 1 ; BGT.S LR10 CR1 loop ;;
    BNE LR9 LR11 final ;;
    SET LR9 CR0 ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ; DEC LR9 1 ;;
final:
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ; B store ;;
check_last:
    SET LR9 CR0 ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ; DEC LR9 1 ; B resume ;;
only:
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR9 1 ;;
    B store ;;
{% macro fast_chunk(tag, first) %}
    LD.MULT R0 LR8 {{ cr.in1 }} ; SET LR9 CR0 ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; DEC LR9 1 ; INC LR10 126 ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; ADD LR7 LR7 {{ cr.mt }} ; INC LR9 1 ;;
fast_loop_{{ tag }}:
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; ADD LR7 LR7 {{ cr.mt }} ; INC LR9 1 ; DEC LR10 1 ; BGT.S LR10 CR1 fast_loop_{{ tag }} ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR9 1 ; INC LR8 1 ; ADD LR7 LR7 {{ cr.mt }} ;;
{% endmacro %}
fast_tile:
    {{ fast_chunk('first', true) }}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; SET LR9 CR0 ; INC LR10 126 ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; ADD LR7 LR7 {{ cr.mt }} ;;
fast_second:
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; ADD LR7 LR7 {{ cr.mt }} ; INC LR9 1 ; DEC LR10 1 ; BGT.S LR10 CR1 fast_second ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR9 1 ; INC LR8 1 ; ADD LR7 LR7 {{ cr.mt }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; SET LR9 CR0 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.mt }} fast_full ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR5 1 ; ADD LR1 LR1 {{ cr.kt }} ;;
    BLT.S LR5 {{ cr.n }} column ;;
    ADD LR0 LR0 {{ cr.astride }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} head ;;
    HALT ;;
fast_full:
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.mt }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR5 1 ; ADD LR1 LR1 {{ cr.kt }} ;;
    BLT.S LR5 {{ cr.n }} column ;;
    ADD LR0 LR0 {{ cr.astride }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
