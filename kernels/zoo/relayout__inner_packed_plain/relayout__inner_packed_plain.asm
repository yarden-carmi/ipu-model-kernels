{# Stream packed input into separately padded output rows. #}
{% if in0_d2 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{cr.in0}} LR0 ;;
    DEC LR2 1 ;;
stream:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ; BLT.S LR1 {{cr.totalrows}} stream ;;
    HALT ;;
{% else %}
{% macro copy(ds) %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ADD LR2 LR1 CR1 ;;
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR6 ;;
    MULT.RC.VE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; DEC LR3 1 ;;
    INC LR6 128 ;;
batch:
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR1 LR4 ;;
row:
{% if in0_d2 > 128 %}
    SET LR9 CR0 ;;
chunk:
    {{copy(cr.full)}}
    INC LR1 1 ; INC LR9 1 ; BLT.S LR9 {{cr.chunks}} chunk ;;
{% endif %}
    {{copy(cr.tail)}}
{% if in0_d2 % 128 == 0 %}
    INC LR1 1 ;;
{% endif %}
    ADD LR5 LR5 {{cr.rem}} ; INC LR8 1 ;;
    BLT.S LR5 {{cr.limit}} no_carry ;;
    SUB LR5 LR5 {{cr.limit}} ; INC LR1 1 ;;
no_carry:
    BLT.S LR8 {{cr.rows}} row ;;
    ADD LR4 LR4 {{cr.batchstride}} ; INC LR7 1 ; BLT.S LR7 {{cr.batches}} batch ;;
    HALT ;;
{% endif %}
