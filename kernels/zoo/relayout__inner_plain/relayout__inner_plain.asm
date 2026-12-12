{# Gather the transposed, packed output in place. LR11 tracks the current
   input row within batch zero; LR7 additionally includes the batch stride. #}
{% macro row(n, ds, tag) %}
    SET LR8 CR0 ; SET LR14 CR0 ;; DEC LR8 1 ; INC LR14 {{n - 1}} ;;
gather_{{tag}}:
    LD.MULT R0 LR7 {{cr.in0}} ;;
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR7 LR7 {{cr.plane}} ; INC LR6 1 ; BLT.S LR6 {{cr.batch_last}} carry_done_{{tag}} ;;
    SET LR6 CR0 ; ADD LR11 LR11 {{cr.chunks}} ;;
    SET LR7 LR11 ;;
carry_done_{{tag}}:
    BLT.S LR8 LR14 gather_{{tag}} ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endmacro %}
{% macro group(count, tag) %}
    SET LR11 LR4 ; SET LR7 LR4 ; SET LR6 CR0 ;;
{% if count // 128 %}
    SET LR13 CR0 ;;
rows_{{tag}}:
    {{row(128, cr.full_ds, tag ~ '_full')}}
    INC LR13 1 ;; BLT.S LR13 {{'LR5' if tag == 'full' else cr.tail_rows}} rows_{{tag}} ;;
{% endif %}
{% if count % 128 %}
    {{row(count % 128, cr.tail, tag ~ '_tail')}}
{% endif %}
{% if tag == 'tail' and ((64 * in0_d0 + 127) // 128) > ((count + 127) // 128) %}
    SET LR13 CR0 ;;
zero_{{tag}}:
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.zero_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR13 1 ;;
    BLT.S LR13 {{cr.zero_rows}} zero_{{tag}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; DEC LR2 1 ;;
pixel:
    SET LR4 LR1 ; SET LR12 CR0 ;;
{% if in0_d1 // 64 %}
group_full:
    {{group(64 * in0_d0, 'full')}}
    ADD LR4 LR4 LR15 ; INC LR12 1 ;;
    BLT.S LR12 LR9 group_full ;;
{% endif %}
{% if in0_d1 % 64 %}
    {{group((in0_d1 % 64) * in0_d0, 'tail')}}
{% endif %}
    INC LR3 1 ; INC LR10 1 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLT.S LR3 LR14 pixel_next ;;
    SET LR3 CR0 ; INC LR1 1 ;;
pixel_next:
    BLT.S LR10 {{cr.width}} pixel ;;
    HALT ;;
