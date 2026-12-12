{# Pack the height slots in output order.  The scalar gather is needed when
   a packed row contains pieces of multiple input rows. #}
{% macro group(tag, n, tailds) %}
{% if in0_d1 % 128 == 0 %}
    SET LR5 CR0 ; SET LR6 LR4 ; SET LR13 CR0 ;;
    INC LR13 {{n}} ;;
{{tag}}_vector_height:
    SET LR7 CR0 ; SET LR14 LR6 ;;
{{tag}}_vector_row:
    LD.MULT.CYCLIC LR14 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR14 1 ; INC LR7 1 ;;
    BLT.S LR7 {{cr.width_stride}} {{tag}}_vector_row ;;
    ADD LR6 LR6 {{cr.height_stride}} ; INC LR5 1 ;;
    BLT.S LR5 LR13 {{tag}}_vector_height ;;
{% else %}
    SET LR5 CR0 ; SUB LR8 LR0 CR1 ; SET LR6 LR4 ;;
    SET LR13 CR0 ;;
    INC LR13 {{n}} ; SET LR10 {{cr.limit128}} ;;
    DEC LR10 1 ;;
{{tag}}_height:
    SET LR7 CR0 ; SET LR9 CR0 ; SET LR14 LR6 ; LD.MULT R0 LR6 {{cr.in0}} ;;
{{tag}}_element:
    MULT.EE LR9 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ;;
    INC LR9 1 ; INC LR7 1 ;;
    BEQ LR8 LR10 {{tag}}_store ;;
{{tag}}_after_store:
    BEQ LR7 {{cr.channel_bound}} {{tag}}_next_height ;;
    BEQ LR9 {{cr.limit128}} {{tag}}_next_chunk ;;
    BEQ CR0 CR0 {{tag}}_element ;;
{{tag}}_next_chunk:
    INC LR14 1 ; SET LR9 CR0 ;;
    LD.MULT R0 LR14 {{cr.in0}} ; BEQ CR0 CR0 {{tag}}_element ;;
{{tag}}_store:
    ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; SUB LR8 LR0 CR1 ;;
    BEQ CR0 CR0 {{tag}}_after_store ;;
{{tag}}_next_height:
    ADD LR6 LR6 {{cr.height_stride}} ; INC LR5 1 ;;
    BLT.S LR5 LR13 {{tag}}_height ;;
{% if (n * in0_d1) % 128 %}
    ACTIVATE.QUANTIZE identity {{tailds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; SUB LR1 LR0 CR1 ;;
batch:
    SET LR3 CR0 ; SET LR15 LR2 ;;
width:
    SET LR4 LR15 ; SET LR11 CR0 ;;
{% if in0_d2 // 14 %}
group_full:
    {{group('full', 14, cr.tail_ds ~ '.L')}}
    ADD LR4 LR4 {{cr.group_stride}} ; INC LR11 1 ;;
    BLT.S LR11 {{cr.group_bound}} group_full ;;
{% endif %}
{% if in0_d2 % 14 %}
    {{group('tail', in0_d2 % 14, cr.tail_ds ~ '.H')}}
{% endif %}
    ADD LR15 LR15 {{cr.width_stride}} ; INC LR3 1 ;;
    SET LR13 CR0 ;;
    INC LR13 {{in0_d3}} ;;
    BLT.S LR3 LR13 width ;;
    ADD LR2 LR2 {{cr.batch_stride}} ; INC LR12 1 ;;
    BLT.S LR12 {{cr.batch_bound}} batch ;;
    HALT ;;
