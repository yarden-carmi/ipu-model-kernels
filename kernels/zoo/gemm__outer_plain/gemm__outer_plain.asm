{% if k == 256 and n == 128 and in0_d1 == 256 and out0_d1 == 128 %}
    SET LR0 CR0 ; SET LR1 LR14 ; SET LR3 CR0 ;;
    SET LR11 CR0 ; SET LR13 {{cr.outer}} ; DEC LR14 1 ;;
    DEC LR3 1 ; DEC LR11 1 ;;
outer_fast:
    SET LR12 {{cr.fullgroups}} ;;
pixel_fast:
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; INC LR11 1 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR1 ; INC LR11 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
channel_fast:
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.full}}.L ; INC LR7 1 ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ; BLT.S LR7 LR14 channel_fast ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ; DEC LR12 1 ;;
    BNE LR12 CR0 pixel_fast ;;
    DEC LR13 1 ;;
    BNE LR13 CR0 outer_fast ;;
    HALT ;;
{% else %}
{% macro group(tag, slots, ds) %}
    SET LR12 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    INC LR12 {{ slots }} ;;
{{tag}}_pixel:
    SET LR4 CR0 ; SET LR5 CR0 ;;
{% if k == 128 and n <= 128 %}
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
{% endif %}
{{tag}}_channel:
    SET LR2 LR11 ; SET LR9 LR4 ; SET LR10 CR0 ;;
{{tag}}_chunk:
{% if k != 128 or n > 128 %}
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
{% endif %}
    LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.full}}.L ; INC LR7 1 ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ; INC LR2 1 ; INC LR10 1{% if k == 128 and n <= 128 %} ; LD.MULT.CYCLIC LR9 {{cr.w}} LR0{% endif %} ;;
{% if k > 128 %}
    BLT.S LR10 {{cr.chunks}} {{tag}}_more ;;
    B {{tag}}_bias ;;
{{tag}}_more:
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ; INC LR2 1 ; INC LR10 1 ;;
    BLT.S LR10 {{cr.chunks}} {{tag}}_more ;;
{{tag}}_bias:
{% endif %}
{% if k != 128 or n > 128 %}
    LD.MULT.CYCLIC LR9 {{cr.w}} LR0 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; INC LR5 1 ; ADD LR4 LR4 {{cr.coeffstep}}{% if k == 128 and n <= 128 %} ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR0{% endif %} ;;
{% if n > 128 %}
    INC LR7 1 ;;
    BLT.S LR7 LR14 {{tag}}_next ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    B {{tag}}_check ;;
{{tag}}_next:
    DEC LR7 1 ;;
{{tag}}_check:
{% endif %}
    BLT.S LR5 {{cr.n}} {{tag}}_channel ;;
    ADD LR11 LR11 {{cr.chunks}} ; DEC LR12 1 ;;
    BNE LR12 CR0 {{tag}}_pixel ;;
{% if n <= 128 or n % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    SET LR13 CR0 ; DEC LR3 1 ;;
outer:
    SET LR6 CR0 ;;
{% set pack = [1, 128 // n] | max %}
{% if out0_d3 // pack > 0 %}
full_group:
    {{ group('full', pack, cr.packed) }}
    INC LR6 1 ;;
    BLT.S LR6 {{cr.fullgroups}} full_group ;;
{% endif %}
{% if out0_d3 % pack %}
    {{ group('tail', out0_d3 % pack, cr.tail) }}
{% endif %}
    INC LR13 1 ;;
    BLT.S LR13 {{cr.outer}} outer ;;
    HALT ;;
{% endif %}
