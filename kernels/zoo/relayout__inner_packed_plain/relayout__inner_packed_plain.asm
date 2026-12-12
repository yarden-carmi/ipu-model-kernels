{# The input has pairs of spatial rows packed along the lane axis. #}
{% macro gather(n, bound, ds, tag, end='') %}
    SUB LR8 LR0 CR1 ; LD.MULT R0 LR6 {{cr.in0}} ;;
{% if n > 1 and n <= 32 %}
{% for i in range(n - 1) %}
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; ADD LR6 LR6 {{cr.plane}} ; LD.MULT R0 LR6 {{cr.in0}} ;;
{% endfor %}
{% elif n > 1 %}
{{tag}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; ADD LR6 LR6 {{cr.plane}} ; LD.MULT R0 LR6 {{cr.in0}} ; BLT.S LR8 {{bound}} {{tag}} ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; INC LR7 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ; {{end}} ;;
{% endmacro %}
{% macro spatial(slot, tag) %}
    SET LR5 CR0 ; SET LR4 CR0 ; SET LR12 LR3 ;;
{% if slot %}
    INC LR5 {{in0_d3 % 128}} ; INC LR12 {{in0_d3 // 128}} ;;
{% endif %}
{{tag}}_pixel:
    SET LR6 LR12 ; SET LR9 CR0 ;;
{% if in0_d1 >= 128 %}
{{tag}}_chunk:
    {{gather(128, cr.full_bound, cr.ds_pair ~ '.L', tag ~ '_gather', 'INC LR9 1 ; BLT.S LR9 ' ~ cr.full_chunks ~ ' ' ~ tag ~ '_chunk')}}
    ADD LR6 LR6 {{cr.plane}} ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{gather(in0_d1 % 128, cr.tail_bound, cr.tail_ds ~ '.L', tag ~ '_tail')}}
{% endif %}
    INC.MODP2 LR5 CR1 7 ; INC LR4 1 ; BLT.S LR4 LR15 {{tag}}_more ;;
    B {{tag}}_done ;;
{{tag}}_more:
    BNE LR5 CR0 {{tag}}_pixel ;;
    INC LR12 1 ; B {{tag}}_pixel ;;
{{tag}}_done:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR7 CR0 ; SET LR11 CR0 ;;
    DEC LR7 1 ;;
batch:
    SET LR2 CR0 ;;
{% if in0_d2 >= 2 %}
pair:
    {{spatial(0, 'even')}}
    {{spatial(1, 'odd')}}
    ADD LR3 LR3 {{cr.pair_stride}} ; INC LR2 1 ; BLT.S LR2 {{cr.pairs}} pair ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{spatial(0, 'last')}}
{% endif %}
    ADD LR1 LR1 {{cr.batch_stride}} ; SET LR3 LR1 ; INC LR11 1 ; BLT.S LR11 {{cr.batches}} batch ;;
    HALT ;;
