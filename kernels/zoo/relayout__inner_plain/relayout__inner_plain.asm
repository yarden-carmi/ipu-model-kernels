{# Transpose the fixed neighbour layouts, gathering channels for each output row.
   Four cyclic load slots cannot retain a complete channel row for reuse by
   the next output pixel; retaining it would require prohibited staging. #}
{% if in0_d0 == 1 and in0_d1 == 1 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    SET LR7 CR0 ; SET LR11 CR0 ;;
    DEC LR7 1 ;;
single_pixel:
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR0 {{cr.full}}.H ; INC LR7 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ;;
    INC.MODP2 LR5 CR1 7 ; INC LR11 1 ; BLT.S LR11 {{cr.width}} single_more ;;
    HALT ;;
single_more:
    BNE LR5 CR0 single_pixel ;;
    INC LR6 1 ; LD.MULT R0 LR6 {{cr.in0}} ; B single_pixel ;;
{% else %}
{% macro group(n, ds, tag, bound) %}
    SET LR6 LR3 ; SUB LR8 LR0 CR1 ; LD.MULT R0 LR6 {{cr.in0}} ;;
{% if n == 2 %}
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full}}.H ; INC LR8 1 ; ADD LR6 LR6 {{cr.stride}} ; LD.MULT R0 LR6 {{cr.in0}} ;;
{% elif n > 2 %}
{{tag}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full}}.H ; INC LR8 1 ; ADD LR6 LR6 {{cr.stride}} ; LD.MULT R0 LR6 {{cr.in0}} ; BLT.S LR8 {{bound}} {{tag}} ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full}}.H ; INC LR8 1 ; INC LR7 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
batch:
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR4 LR12 ;;
pixel:
    SET LR3 LR4 ;;
{% if in0_d1 // 64 %}
    SET LR10 CR0 ;;
chunk:
    {{group(64, cr.full, 'full', cr.fullbound)}}
    ADD LR3 LR6 {{cr.stride}} ; INC LR10 1 ; BLT.S LR10 {{cr.chunks}} chunk ;;
{% endif %}
{% if in0_d1 % 64 %}
    {{group(in0_d1 % 64, cr.tail, 'tail', cr.tailbound)}}
{% endif %}
    INC.MODP2 LR5 CR1 7 ; INC LR11 1 ; BLT.S LR11 {{cr.width}} more ;;
    ADD LR12 LR12 {{cr.plane}} ; INC LR13 1 ; BLT.S LR13 {{cr.batches}} batch ;;
    HALT ;;
more:
    BNE LR5 CR0 pixel ;;
    INC LR4 1 ; B pixel ;;
{% endif %}
