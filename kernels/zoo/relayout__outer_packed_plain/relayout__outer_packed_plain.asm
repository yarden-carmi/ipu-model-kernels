{# Gather pairs of features from each packed group. #}
{% macro gather(n, tag, ds, advance=false) %}
    ADD LR6 LR3 LR14 ; ADD LR7 LR4 LR14 ; SET LR8 CR0 ;;
    DEC LR8 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
{% if n >= 4 %}
    SET LR5 CR0 ;;
{% if n // 2 > 2 %}    INC LR5 {{ n // 2 - 2 }} ;;
{% endif %}
{% endif %}
    LD.MULT R0 LR6 {{cr.in0}} ;;
{% if n >= 4 %}
{{tag}}:
    MULT.EE LR1 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full_ds}}.H ; INC LR8 1 ; INC LR9 1 ; LD.MULT R0 LR7 {{cr.in0}} ;;
    MULT.EE LR2 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full_ds}}.H ; INC LR8 1 ; ADD LR6 LR6 {{cr.group_rows}} ; ADD LR7 LR7 {{cr.group_rows}} ; LD.MULT R0 LR6 {{cr.in0}} ; BLT.S LR9 LR5 {{tag}} ;;
{% endif %}
{% if n > 1 %}
    MULT.EE LR1 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full_ds}}.H ; INC LR8 1 ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% if n % 2 %}
    MULT.EE LR2 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full_ds}}.H ; INC LR8 1 ; ADD LR6 LR6 {{cr.group_rows}} ; LD.MULT R0 LR6 {{cr.in0}} ;;
    MULT.EE LR1 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full_ds}}.H ; INC LR8 1 ;;
{% else %}
    MULT.EE LR2 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full_ds}}.H ; INC LR8 1 ;;
{% endif %}
{% else %}
    MULT.EE LR1 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full_ds}}.H ; INC LR8 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR10 ; INC LR10 1{% if advance %} ; ADD LR14 LR14 {{cr.chunk_stride}}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR15 CR0 ; DEC LR10 1 ;;
batch:
    SET LR1 CR0 ; SET LR2 {{cr.odd_lane}} ; SET LR3 LR15 ;;
    ADD LR4 LR15 {{cr.odd_row}} ; SET LR12 CR0 ;;
row:
    SET LR14 CR0 ;;
{% if in0_d2 >= 128 %}
{% if in0_d2 // 128 <= 32 %}
{% for i in range(in0_d2 // 128) %}
    {{gather(128, 'full_gather_' ~ i, cr.full_ds ~ '.L', not loop.last or in0_d2 % 128 != 0)}}
{% endfor %}
{% else %}
    SET LR13 CR0 ;;
chunk:
    {{gather(128, 'full_gather', cr.full_ds ~ '.L')}}
    ADD LR14 LR14 {{cr.chunk_stride}} ;;
    INC LR13 1 ; BLT.S LR13 {{cr.chunk_bound}} chunk ;;
{% endif %}
{% endif %}
{% if in0_d2 % 128 %}
    {{gather(in0_d2 % 128, 'tail_gather', cr.tail_ds ~ '.L')}}
{% endif %}
    INC.MODP2 LR1 CR1 7 ; INC.MODP2 LR2 CR1 7 ;;
    BNE LR1 CR0 even_ok ;; 
    INC LR3 1 ;;
even_ok:
    BNE LR2 CR0 odd_ok ;;
    INC LR4 1 ;;
odd_ok:
    INC LR12 1 ; BLT.S LR12 {{cr.row_bound}} row ;;
    ADD LR15 LR15 {{cr.batch_rows}} ; INC LR11 1 ; BLT.S LR11 {{cr.batch_bound}} batch ;;
    HALT ;;
