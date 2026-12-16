{% set chunks = (s0_k + 127) // 128 %}
{% macro integer(reg, value) %}
    SET {{reg}} CR0 ;;
{% for bit in range(value.bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
{% if (value // (2 ** bit)) % 2 %}    INC {{reg}} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
    SET LR1 CR0 ; SET LR12 CR0 ; SET LR15 CR0 ;;
block:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 LR15 ;;
    SET LR6 LR1 ; SET LR0 CR0 ;;
channel:
    SET LR14 CR0 ;;
    SET LR5 LR4 ; SET LR13 CR0 ;;
residual:
    LD.MULT R0 LR5 {{cr.in1}} ;;
    MULT.EE LR0 CR1 0 LR14 {{cr.full}}.L {{cr.qf_in1}}.L ; AGG.SUM.FIRST LR13 {{cr.one}}.L ; ADD LR5 LR5 {{cr.res_stride}} ;;
    INC LR13 1 ;;
    BLT.S LR13 {{cr.slot}} residual ;;
    LD.MULT R0 LR3 {{cr.w}} ;;
    SET LR9 LR3 ;;
    INC LR9 1 ;;
    MULT.VE LR14 CR1 0 LR14 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; SET LR7 LR12 ; SET LR8 CR0 ;;
position:
    SET LR11 LR9 ;;
{% for i in range(chunks) %}
    LD.MULT.CYCLIC LR11 {{cr.w}} LR14 ;;
    LD.MULT R0 LR7 {{cr.in0}} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR8 {{cr.full}}.L ; INC LR11 1 ; INC LR7 1 ;;
{% endfor %}
    INC LR8 1 ;;
    BLT.S LR8 {{cr.slot}} position ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
    ADD LR6 LR6 {{cr.blocks}} ;;
{{ integer('LR10', chunks + 1) }}
    ADD LR3 LR3 LR10 ; INC LR2 1 ; INC LR0 1 ;;
    BEQ LR2 {{cr.s0_n}} next_block ;;
    BLT.S LR0 {{cr.slot}} channel ;;
    SET LR0 CR0 ; INC LR4 1 ; B channel ;;
next_block:
    INC LR1 1 ;;
    BEQ LR1 {{cr.blocks}} done ;;
{{ integer('LR10', 128 * chunks) }}
    ADD LR12 LR12 LR10 ;;
{{ integer('LR10', 128 * ((in1_d2 + 127) // 128)) }}
    ADD LR15 LR15 LR10 ; B block ;;
done:
    HALT ;;
