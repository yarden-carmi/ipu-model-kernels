{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set rq = cr.qf_in1 ~ '.L' %}
{% set full = cr.store ~ '.L' %}
{% macro store(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ rq }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ oq }} {{ cr.out0 }} LR6 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR12 CR0 ; INC LR1 128 ;;
batch:
    SET LR2 LR12 ; SET LR10 CR0 ; SET LR11 CR0 ;;
line:
    SET LR4 CR0 ; SET LR5 LR10 ;;
row:
    SET LR7 CR0 ; SET LR9 CR0 ;;
    DEC LR7 1 ;;
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ;;
pixel:
    SUB LR3 LR2 {{ cr.in_strip }} ; SET LR8 CR0 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.in_strip }} ;;
tap:
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ; INC LR7 1 ; BEQ LR8 {{ cr.last_k }} last_tap ;;
    MULT.RC.VE LR1 LR5 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.in_strip }} ; INC LR8 1 ; B tap ;;
last_tap:
    MULT.RC.VE LR1 LR5 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR9 1 ;;
    INC LR4 1 ; INC LR5 1 ;;
    BEQ LR4 {{ cr.in0_d3 }} line_store ;;
    BLT.S LR9 {{ cr.out_pack }} pixel ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    {{ store(full) }}
    INC LR6 1 ; B row ;;
line_store:
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    {{ store(cr.store ~ '.H') }}
    INC LR6 1 ;;
    BEQ LR6 {{ cr.out_rows }} done ;;
    INC LR11 1 ; ADD LR10 LR10 {{ cr.in0_d3 }} ;;
    BEQ LR11 {{ cr.in0_d2 }} next_batch ;;
    BLT.S LR10 LR14 line ;;
    SET LR10 CR0 ; INC LR2 1 ; B line ;;
next_batch:
    ADD LR12 LR12 LR15 ; B batch ;;
done:
    HALT ;;
