{% set ipack = [in0_d2, 128 // in0_d3] | min %}
{% set opack = 128 // out0_d2 %}
{% macro integer(reg, value) %}
    SET {{reg}} CR0 ;;
{% for bit in range(value.bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD {{reg}} {{reg}} {{reg}} ;; {% endif %}
{% if (value // 2**bit) % 2 %}    INC {{reg}} 1 ;; {% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ;;
channel:
    SET LR8 CR0 ;;
group:
    SET LR5 CR0 ; SET LR15 CR0 ;;
column:
    SET LR9 CR0 ; SET LR14 CR0 ; SET LR1 LR8 ;;
pixel:
    SET LR3 LR12 ;;
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; SET LR2 LR14 ; SET LR4 {{cr.s0_k}} ; LD.MULT R0 LR2 {{cr.in0}} ;;
kloop:
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; DEC LR4 1 ;;
    BEQ LR4 CR0 kdone ;;
    ADD LR2 LR2 {{cr.plane}} ; LD.MULT R0 LR2 {{cr.in0}} ; B kloop ;;
kdone:
    SET LR6 LR7 ;;
{% for i in range(((in1_d2 * in1_d3 + 127) // 128).bit_length() - 1) %}
    ADD LR6 LR6 LR6 ;;
{% endfor %}
    ADD LR6 LR6 LR14 ; LD.MULT R0 LR6 {{cr.in1}} ;;
    MULT.EE LR1 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; AGG.SUM LR5 {{cr.one}}.L ; INC LR9 1 ;;
    INC LR5 1 ;;
    BEQ LR9 {{cr.height}} column_done ;;
{% if ipack > 1 %}
    INC LR1 {{in0_d3}} ;;
{% if in0_d2 > ipack %}
    SET LR2 LR9 ;;
{% for j in range(1, (in0_d2-1)//ipack + 1) %}
    DEC LR2 {{ipack}} ; BEQ LR2 CR0 wrap_{{j}} ;;
{% endfor %}
    B pixel ;;
{% for j in range(1, (in0_d2-1)//ipack + 1) %}
wrap_{{j}}:
    SET LR1 LR8 ; INC LR14 1 ; B pixel ;;
{% endfor %}
{% else %}
    B pixel ;;
{% endif %}
{% else %}
    INC LR14 1 ; B pixel ;;
{% endif %}
column_done:
    INC LR8 1 ; INC LR15 1 ;;
    BEQ LR8 {{cr.width}} group_done ;;
    {{integer('LR2', opack)}}
    BLT.S LR15 LR2 column ;;
group_done:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR10 ;;
    INC LR10 1 ;;
    BLT.S LR8 {{cr.width}} group ;;
    {{integer('LR2', 4 * (s0_k + 1))}}
    ADD LR12 LR12 LR2 ; INC LR7 1 ;;
    BLT.S LR7 {{cr.s0_n}} channel ;;
    HALT ;;
