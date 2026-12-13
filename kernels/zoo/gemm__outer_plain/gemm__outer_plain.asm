{# Compute each channel/height-tile/column row directly from channel-lane dots. #}
{% macro tile(label, count, ds) %}
    SET LR6 {{cr.width}} ; SET LR13 LR11 ;;
{{label}}_width:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR1 LR13 ;;
    DEC LR4 1 ; INC LR5 {{count}} ;;
{{label}}_height:
    SET LR2 LR8 ; INC LR4 1 ;;
    DEC LR2 1 ;;
    LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{cr.masks}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.masks}}.H ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{cr.masks}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.masks}}.H ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
{% if k <= 128 %}
    MULT.EE LR0 CR1 0 LR0 {{cr.masks}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.masks}}.H ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.masks}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.masks}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.masks}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.masks}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.masks}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.masks}}.L ; ADD LR1 LR1 {{cr.rowstep}} ; DEC LR5 1 ; BNE LR5 CR1 {{label}}_height ;;
{% else %}
    MULT.EE LR0 CR1 0 LR0 {{cr.masks}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.masks}}.H ; SET LR12 {{cr.chunks}} ;;
    SET LR15 LR1 ;;
    DEC LR15 1 ;;
{{label}}_chunk:
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ; INC LR15 1 ;;
    LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.masks}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.masks}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.masks}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.masks}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.masks}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.masks}}.L ; DEC LR12 1 ; BNE LR12 CR1 {{label}}_chunk ;;
    ADD LR1 LR1 {{cr.rowstep}} ; DEC LR5 1 ; BNE LR5 CR1 {{label}}_height ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ; ADD LR13 LR13 {{cr.chunks}} ; DEC LR6 1 ; BNE LR6 CR1 {{label}}_width ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR7 CR0 ;;
    SET LR10 {{cr.batches}} ; DEC LR3 1 ;;
batch:
    SET LR8 CR0 ; SET LR9 {{cr.channels}} ;;
channel:
    SET LR11 LR7 ;;
{% if in0_d2 // 128 %}
    SET LR14 CR0 ;;
{% for i in range(0, in0_d2 // 128, 255) %}
    INC LR14 {{ [255, in0_d2 // 128 - i] | min }} ;;
{% endfor %}
full_tile:
    {{tile('full', 128, cr.masks ~ '.L')}}
    SET LR15 {{cr.rowstep}} ;;
{% for i in range(7) %}
    ADD LR15 LR15 LR15 ;;
{% endfor %}
    ADD LR11 LR11 LR15 ; DEC LR14 1 ; BNE LR14 CR1 full_tile ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{tile('tail', in0_d2 % 128, cr.tail ~ '.L')}}
{% endif %}
    ADD LR8 LR8 {{cr.coeff_stride}} ; DEC LR9 1 ; BNE LR9 CR1 channel ;;
    ADD LR7 LR7 {{cr.batch_stride}} ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
