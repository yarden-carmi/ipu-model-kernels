{# Gather one packed group in output lane order; neighbour layouts require the transpose. #}
{% macro group(n, bound, ds, tag) %}
{% if in0_d0 == 1 %}
    SUB LR8 LR0 CR1 ; SET LR6 LR3 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{% if n > 0 %}
{{tag}}_fast:
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full}}.H ; INC LR8 1 ; ADD LR6 LR6 {{cr.stride}} ; LD.MULT R0 LR6 {{cr.in0}} ; BLT.S LR8 {{bound}} {{tag}}_fast ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full}}.H ; INC LR8 1 ; INC LR7 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ;;
{% else %}
    SET LR4 CR0 ; SUB LR8 LR0 CR1 ; SET LR6 LR3 ;;
{{tag}}_row:
    SET LR9 LR6 ; SET LR10 CR0 ;;
{{tag}}_batch:
    LD.MULT R0 LR9 {{cr.in0}} ;;
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full}}.H ; INC LR8 1 ; ADD LR9 LR9 {{cr.plane}} ;;
    BNE LR8 LR14 {{tag}}_notfull ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ; SUB LR8 LR0 CR1 ;;
{{tag}}_notfull:
    INC LR10 1 ; BLT.S LR10 {{cr.batches}} {{tag}}_batch ;;
    ADD LR6 LR6 {{cr.stride}} ; INC LR4 1 ; BLT.S LR4 {{bound}} {{tag}}_row ;;
{% if (n + 1) * in0_d0 % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ;;
{% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR7 CR0 ;;
    INC LR14 127 ; DEC LR7 1 ;;
pixel:
    SET LR3 LR12 ; SET LR11 CR0 ;;
{% if in0_d1 >= 64 %}
group:
    {{group(63, lr.fastbound if in0_d0 == 1 else lr.fullbound, cr.tail, 'full')}}
    ADD LR3 LR3 {{cr.groupstep}} ; INC LR11 1 ; BLT.S LR11 {{cr.groups}} group ;;
{% endif %}
{% if in0_d1 % 64 %}
    {{group(in0_d1 % 64 - 1, lr.shortbound if in0_d0 == 1 else cr.rowbound, cr.last, 'partial')}}
{% endif %}
    INC.MODP2 LR5 CR1 7 ; INC LR13 1 ; BLT.S LR13 {{cr.width}} more ;;
    HALT ;;
more:
    BNE LR5 CR0 pixel ;;
    INC LR12 1 ; B pixel ;;
