{# Gather each output row from the packed input bands, in place. #}
{% macro gather(n, ds, tag) %}
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% if n > 1 %}
    DEC LR8 1 ; SET LR5 CR0 ;; INC LR5 {{n - 2}} ;;
gather_{{tag}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR7 LR7 {{cr.step}} ; LD.MULT R0 LR7 {{cr.in0}} ; INC LR9 1 ; BLT.S LR9 LR5 gather_{{tag}} ;;
{% endif %}
{% if n == 1 %}    DEC LR8 1 ;; {% endif %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;; DEC LR2 1 ; SET LR11 CR0 ; SET LR12 CR0 ;;
outer:
    SET LR3 LR11 ; SET LR4 LR12 ; SET LR13 CR0 ;;
inner:
    SET LR7 LR4 ; SET LR14 CR0 ;;
{% if in0_d2 // 128 %}
full:
    {{gather(128, cr.full_ds, 'full')}}
    ADD LR7 LR7 {{cr.step}} ; INC LR14 1 ;;
    BLT.S LR14 {{cr.chunks}} full ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{gather(in0_d2 % 128, cr.tail, 'tail')}}
{% endif %}
    INC LR3 {{in0_d0 % 128}} ; INC LR4 {{in0_d0 // 128}} ;;
    BLT.S LR3 {{cr.limit}} no_carry ;;
    DEC LR3 128 ; INC LR4 1 ;;
no_carry:
    INC LR13 1 ;; BLT.S LR13 {{cr.dim1}} inner ;;
    INC LR11 1 ;; BLT.S LR11 {{cr.limit}} no_outer_carry ;;
    SET LR11 CR0 ; INC LR12 1 ;;
no_outer_carry:
    INC LR10 1 ;; BLT.S LR10 {{cr.dim0}} outer ;;
    HALT ;;
