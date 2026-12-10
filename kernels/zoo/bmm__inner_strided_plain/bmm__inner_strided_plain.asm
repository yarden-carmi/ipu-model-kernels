{# Extract each key head and apply its exact power-of-two scale once,
   then stream the compact keys for every query of that head. #}
{% macro keys(tag, acc) %}
{{ tag }}:
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; {{ acc }} ;
    ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_in1 }}.L {{ cr.keys }} LR6 ;;
    INC LR6 1 ; ADD LR5 LR5 {{ cr.strides }}.H ; BLT.S LR6 LR11 {{ tag }} ;;
    B queries ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 {{ cr.s0_b }} ; SET LR14 CR0 ; SET LR3 CR0 ;;
    INC LR14 128 ; SET LR9 CR0 ; SET LR11 {{ cr.sizes }}.H ;;
    DEC LR9 1 ; DEC LR11 1 ; SET LR13 LR11 ;;
    DEC LR13 1 ;;
head:
    SET LR5 LR1 ; SET LR6 CR0 ; BEQ {{ cr.headstep }} LR14 keys_full ;;
    BNE LR2 LR0 keys_upper ;;
{{ keys('keys_lower', 'ACC.STRIDE 64 off on LR0') }}
{{ keys('keys_upper', 'ACC.STRIDE 64 off on_inv LR0') }}
{{ keys('keys_full', 'ACC.ADD.FIRST') }}

{% macro dot() -%}
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.widths }}.L ;
{%- endmacro %}
queries:
    SET LR7 LR1 ; SET LR8 {{ cr.sizes }}.L ;;
query:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; SET LR10 LR9 ; SET LR12 CR0 ;;
    LD.MULT R0 LR0 {{ cr.keys }} ; BEQ LR11 LR0 last_key ;;
key:
    {{ dot() }} INC LR10 1 ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.keys }} ; BLT.S LR12 LR13 key ;;
last_key:
    {{ dot() }} INC LR10 1 ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR7 LR7 {{ cr.strides }}.L ; DEC LR8 1 ; BNE LR8 CR1 query ;;
    DEC LR4 1 ; BEQ LR4 CR1 done ;;
    ADD LR2 LR2 {{ cr.headstep }} ;;
    BLT.S LR2 LR14 head ;;
    SET LR2 CR0 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
