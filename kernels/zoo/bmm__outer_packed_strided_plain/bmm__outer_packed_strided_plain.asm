{# Keep the feature-row sweep, with the key row on the lanes and the
   packed query addressed by its (row, lane) pair. #}
{% macro normalize(tag, row, lane, ready=None) %}
{{ tag }}_carry:
    SET LR10 CR0 ;;
    INC LR10 128 ;;
    BLT.S {{ lane }} LR10 {{ ready or tag ~ '_ready' }} ;;
    DEC {{ lane }} 128 ; INC {{ row }} 1 ; B {{ tag }}_carry ;;
{% if not ready %}{{ tag }}_ready:{% endif %}
{% endmacro %}

{% macro product(first=false) -%}
MULT.RC.VE LR0 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}

{% macro sweep(tag) %}
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.vec }}.L ; SET LR10 {{ cr.k }} ;;
    BEQ LR10 CR1 {{ tag }}_single ;;
    {{ product(true) }} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.feature_step }} ; DEC LR10 1 ;;
{{ tag }}_reduce:
    LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.vec }}.L ; BEQ LR10 CR1 {{ tag }}_last ;;
    {{ product() }} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.feature_step }} ; DEC LR10 1 ; B {{ tag }}_reduce ;;
{{ tag }}_last:
    {{ product() }} ; B store ;;
{{ tag }}_single:
    {{ product(true) }} ; B store ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR11 {{ cr.vec }}.H ;;
    SET LR6 CR0 ; DEC LR14 1 ;;
head:
    SET LR5 {{ cr.m }} ; SET LR7 LR2 ;;
token:
    SET LR4 CR0 ;;
tile:
    ADD LR8 LR1 LR4 ; SET LR9 LR7 ; SET LR13 LR6 ;;
    SET LR10 {{ cr.vec }}.L ;;
    BLT.S LR10 LR0 packed_sweep ;;
    DEC LR10 3 ;;
    BEQ LR10 LR0 wide_packed_sweep ;;
    {{ sweep('aligned') }}
wide_packed_sweep:
    SET LR10 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.feature_step }} ; DEC LR10 1 ; INC LR8 2 ;;
    B wide_odd ;;
wide_even:
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.feature_step }} ; DEC LR10 1 ; INC LR8 2 ;;
wide_odd:
    BEQ LR10 CR0 store ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; INC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR13 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR13 CR1 ; INC LR8 2 ;;
    MULT.RC.VE LR13 LR6 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.feature_step }} ; DEC LR10 1 ;;
    BNE LR10 CR0 wide_even ; SET LR13 LR6 ;;
    B store ;;
packed_sweep:
    SET LR4 CR0 ; SET LR10 {{ cr.k }} ;;
packed_loop:
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.feature_step }} ; DEC LR10 1 ;;
    BEQ LR10 CR0 packed_store ;;
    SUB LR4 LR4 {{ cr.vec }}.L ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR4 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.feature_step }} ; INC LR8 1 ; DEC LR10 1 ;;
packed_more:
    BEQ LR10 CR0 packed_store ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {% if k % 2 == 0 %}LD.MULT R0 LR9 {{ cr.in0 }} ; {% endif %}ADD LR9 LR9 {{ cr.feature_step }} ; DEC LR10 1 ;;
    BEQ LR10 CR0 packed_store ;;
    {% if k % 2 != 0 %}LD.MULT R0 LR9 {{ cr.in0 }} ;;{% endif %}
    MULT.RC.VE LR4 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.feature_step }} ; INC LR8 1 ; DEC LR10 1 ; B packed_more ;;
packed_store:
    SET LR4 CR0 ; B store ;;
store:
    INC LR4 1 ;;
    BEQ LR4 {{ cr.tiles }} tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 next_head ;;
    SET LR10 {{ cr.m }} ; ADD LR6 LR6 {{ cr.in0_d0 }} ;;
    SUB LR10 LR10 LR5 ;;
    INC.MODP2 LR10 CR0 6 ;;
    BNE LR10 CR0 token_carry ;;
    SET LR10 {{ cr.in0_d0 }} ;;
    INC.MODP2 LR10 CR0 1 ;;
    BEQ LR10 CR0 token_carry ;;
    INC LR6 64 ;;
    {{ normalize('token', 'LR7', 'LR6') }}
    B token ;;
next_head:
    DEC LR12 1 ;;
    BEQ LR12 CR0 done ;;
    SUB LR10 LR4 CR1 ; DEC LR11 1 ;;
    SUB LR1 LR8 LR10 ;;
    ADD LR2 LR2 {{ cr.head_step }} ; BNE LR11 CR0 new_head ;;
    ADD LR1 LR1 LR15 ; SET LR11 {{ cr.vec }}.H ;;
    SUB LR2 LR2 {{ cr.group_step }} ; SET LR10 {{ cr.in0_d0 }} ;;
    BEQ LR10 CR1 new_head ;;
    INC LR3 1 ;;
    {{ normalize('plane', 'LR2', 'LR3', 'new_head') }}
new_head:
    SET LR6 LR3 ; B head ;;
done:
    HALT ;;
