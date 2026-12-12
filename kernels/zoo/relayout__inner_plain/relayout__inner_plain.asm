{# Transpose the lane dimension: gather one input row per output lane. #}
{% macro gather(n, bound, ds, tag) %}
    SET LR8 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    DEC LR8 1 ;;
{% if n > 1 %}
{{tag}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full_ds}}.H ; INC LR8 1 ; ADD LR6 LR6 {{cr.stride}} ; LD.MULT R0 LR6 {{cr.in0}} ; BLT.S LR8 {{bound}} {{tag}} ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full_ds}}.H ; INC LR8 1 ; INC LR7 1 ; ADD LR6 LR6 {{cr.stride}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR7 CR0 ;; DEC LR7 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR10 LR3 ;;
feature:
    SET LR6 LR10 ; SET LR9 CR0 ;;
{% if in0_d1 >= 128 %}
chunk:
    {{gather(128, cr.full_bound, cr.full_ds ~ '.L', 'full_gather')}}
    INC LR9 1 ; BLT.S LR9 {{cr.chunks}} chunk ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{gather(in0_d1 % 128, cr.tail_bound, cr.tail_ds ~ '.L', 'tail_gather')}}
{% endif %}
{% if in0_d2 > 128 %}
    INC.MODP2 LR5 CR1 7 ;;
    BNE LR5 CR0 no_wrap ;;
    INC LR10 1 ;;
no_wrap:
{% else %}
    INC LR5 1 ;;
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{cr.features}} feature ;;
    ADD LR3 LR3 {{cr.batch_stride}} ; INC LR1 1 ; BLT.S LR1 {{cr.batches}} batch ;;
    HALT ;;
