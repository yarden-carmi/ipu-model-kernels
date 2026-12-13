{% set iq = cr.qf_in0 ~ '.L' %}
{% set rq = cr.qf_in1 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.masks ~ '.L' %}
{% macro mac() %}MULT.RC.VE LR0 LR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD{% endmacro %}
{% macro store(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ rq }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ oq }} {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR9 CR0 ; SET LR10 {{ cr.rows }} ;;
row:
    SET LR5 {{ cr.tiles }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
tile:
    INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ; ADD LR6 LR3 {{ cr.s0_k }} ; SET LR7 LR2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ;;
{% if s0_k > 1 %}
k_loop:
    {{ mac() }} ; ADD LR7 LR7 {{ cr.mtiles }} ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; BLT.S LR3 LR6 k_loop ;;
{% endif %}
    {{ mac() }} ;;
    LD.MULT R0 LR4 {{ cr.in1 }} ; DEC LR5 1 ;;
{% if s0_n % 128 %}
    BEQ LR5 CR0 tail ;;
    {{ store(full) }}
    INC LR4 1 ; B tile ;;
tail:
    {{ store(cr.masks ~ '.H') }}
{% else %}
    {{ store(full) }}
    INC LR4 1 ; BNE LR5 CR0 tile ;;
{% endif %}
{% if s0_n % 128 %}
    INC LR4 1 ;;
{% endif %}
    DEC LR10 1 ; INC LR9 1 ; INC LR1 1 ;;
    BEQ LR10 CR0 done ;;
    BEQ LR9 {{ cr.in0_d1 }} next_batch ;;
    BLT.S LR1 LR15 row ;;
    SET LR1 CR0 ; INC LR2 1 ; B row ;;
next_batch:
    SET LR1 CR0 ; SET LR9 CR0 ; ADD LR2 LR2 {{ cr.batch_jump }} ; B row ;;
done:
    HALT ;;
