{% macro tile(count, label, limit, ds) %}
    SUB LR4 LR8 CR1 ; SET LR3 CR0 ;;
{% if k <= 128 %}    DEC LR3 1 ;; {% endif %}
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
{% if k <= 128 %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    LD.MULT R1 LR4 {{cr.w}} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 1 ;;
{% if count > 1 %}
{{label}}_pixel:
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; INC LR3 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 1 ; BLT.S LR3 {{limit}} {{label}}_pixel ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; INC LR3 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ;;
{% else %}
{{label}}_pixel:
    SET LR6 LR4 ; SET LR7 {{cr.chunks}} ;;
{{label}}_chunk:
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 1 ;;
    LD.MULT R0 LR6 {{cr.w}} ; INC LR6 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; LD.MULT R0 LR6 {{cr.w}} ; INC LR6 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; DEC LR7 1 ; BNE LR7 CR1 {{label}}_chunk ;;
    INC LR3 1 ; BLT.S LR3 {{limit}} {{label}}_pixel ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
{% endmacro %}
{% macro group(pixels, name, limit, ds) %}
{% for t in range((pixels + 127)//128) %}
{% set count = [128, pixels - t*128]|min %}
{{ tile(count, name ~ '_' ~ t, lr.limit128 if count == 128 else limit, cr.full if count == 128 else ds) }}
{% endfor %}
{% set skip = ((9*in0_d3 + 511)//512)*4 - (pixels+127)//128 %}
{% for s in range(skip) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    DEC LR5 1 ; SET LR14 {{cr.in0_d0}} ;;
batch:
    SET LR8 CR0 ;;
channel:
    SUB LR2 LR9 CR1 ;;
{% if in0_d2 // 9 %}
    SET LR10 CR0 ;;
group_loop:
{{ group(9*in0_d3, 'full', cr.full_limit, cr.full_ds) }}
    INC LR10 1 ; BLT.S LR10 {{lr.groups_limit}} group_loop ;;
{% endif %}
{% if in0_d2 % 9 %}
{{ group((in0_d2 % 9)*in0_d3, 'last', lr.last_limit, cr.last_ds) }}
{% endif %}
    ADD LR8 LR8 {{cr.weight_pitch}} ; BLT.S LR8 {{cr.weight_last}} channel ;;
    ADD LR9 LR9 {{cr.batch_pitch}} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
