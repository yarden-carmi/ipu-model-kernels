{# Walk each packed group in input order, gathering the unpadded elements. #}
{% macro group(count, tag) %}
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;; DEC LR8 1 ; INC LR9 {{count}} ;;
item_{{tag}}:
    SET LR3 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
element_{{tag}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    INC LR8 1 ;; BLT.S LR8 {{cr.lane_end}} not_full_{{tag}} ;; DEC LR8 1 ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; SET LR8 CR0 ;;
not_full_{{tag}}:
    DEC LR8 1 ;;
    INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR3 {{cr.lane_end}} no_chunk_{{tag}} ;;
    SET LR3 CR0 ; INC LR1 1 ;; LD.MULT R0 LR1 {{cr.in0}} ;;
no_chunk_{{tag}}:
    BLT.S LR6 {{cr.width_end}} element_{{tag}} ;;
{% if in0_d2 % 128 %}    INC LR1 1 ;; {% endif %}
    INC LR5 1 ;; BLT.S LR5 LR9 item_{{tag}} ;;
{% if (count * in0_d2) % 128 %}
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endif %}
{% if ((64 * in0_d2 + 127) // 128) - ((count * in0_d2 + 127) // 128) > 0 %}
    SET LR10 CR0 ;;
zero_{{tag}}:
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR10 1 ;; BLT.S LR10 {{cr.zero_rows}} zero_{{tag}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; DEC LR2 1 ; SET LR4 CR0 ;;
batch:
{% if in0_d1 // 64 %}
    SET LR7 CR0 ;;
group_full:
    {{group(64, 'full')}}
    INC LR7 1 ;; BLT.S LR7 LR13 group_full ;;
{% endif %}
{% if in0_d1 % 64 %}    {{group(in0_d1 % 64, 'tail')}} {% endif %}
    INC LR4 1 ;; BLT.S LR4 LR12 batch ;;
    HALT ;;
