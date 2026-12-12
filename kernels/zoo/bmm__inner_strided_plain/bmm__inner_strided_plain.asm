{# Query features are streamed in blocks of 64, which never straddle
   a physical query row. Each key row supplies a whole output tile. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ;
{%- endmacro %}
{% macro key() -%}
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.tiles }} ;
{%- endmacro %}
{% macro emit(half) %}
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.dot }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.dot }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.heads }}.H ;;
batch:
    SET LR6 {{ cr.heads }}.L ; SET LR7 LR1 ;;
head:
    SET LR8 LR7 ; SET LR9 {{ cr.counts }}.L ;;
row:
    SET LR12 CR0 ;;
tile:
    ADD LR10 LR3 LR12 ; SET LR11 LR2 ; SET LR13 {{ cr.counts }}.H ;;
    SET LR15 LR8 ; SET LR14 LR11 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR15 {{ cr.in0 }} ; INC LR14 61 ; DEC LR11 1 ;;
    {{ mac(true) }} {{ key() }} INC LR11 1 ; B stream ;;
more:
    {{ key() }} INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 load_query ;;
    INC LR15 1 ;;
load_query:
    LD.MULT R0 LR15 {{ cr.in0 }} ; SET LR14 LR11 ;;
    INC LR14 61 ; DEC LR11 1 ;;
stream:
    {{ mac() }} {{ key() }} INC LR11 1 ; BLT.S LR11 LR14 stream ;;
    DEC LR13 64 ;;
    BEQ LR13 CR0 final_mac ;;
    {{ mac() }} INC LR11 1 ; B more ;;
final_mac:
    {{ mac() }} INC LR11 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.tiles }} full ;;
    {{ emit('H') }}
    INC LR4 1 ; ADD LR8 LR8 {{ cr.arows }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    SUB LR3 LR10 LR12 ;;
    ADD LR3 LR3 {{ cr.tiles }} ;;
    INC LR3 1 ;;
    ADD LR2 LR2 {{ cr.counts }}.H ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
normalize:
    BLT.S LR2 LR13 next_head ;;
    SUB LR2 LR2 LR13 ; INC LR7 1 ; B normalize ;;
next_head:
    DEC LR6 1 ; BNE LR6 CR1 head ;;
    DEC LR5 1 ; BEQ LR5 CR1 done ;;
    ADD LR1 LR1 {{ cr.astep }} ; SET LR2 CR0 ;;
    B batch ;;
full:
    {{ emit('L') }}
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
