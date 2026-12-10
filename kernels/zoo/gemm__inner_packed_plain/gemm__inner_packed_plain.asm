{% set group = 32 if out0_d2 * out0_d3 >= 128 and out0_d2 * out0_d3 % 128 == 0 else 16 %}
{% set pipeline = out0_d2 * out0_d3 % 128 == 0 and s0_k > 1 %}
# Precompute one spatial sum per input block and reuse it for all channels.
{% macro sum_group(count, repeat=false) %}
    {% for j in range(count) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD{% if loop.first %}.FIRST{% endif %}
    {%- if not loop.last or repeat %} ; ADD LR5 LR5 {{cr.stride}} ; LD.MULT.CYCLIC LR5 {{cr.in0}} LR0{% endif %}
    {%- if loop.last %} ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_in0}}.L {{cr.sums}} LR12{% endif %}
    {%- if loop.last and repeat %} ; DEC LR6 1 ; BNE LR6 CR1 sum_blocks{% endif %}
    {%- if loop.first and s0_k > group %} ; ADD LR12 LR12 {{cr.stride}}{% endif %} ;;
    {% endfor %}
{% endmacro %}
# The first input stays in cyclic slot 1 for its low-coefficient multiply.
# The correction multiplies also preload the next input block and coefficients.
{% macro dot_group(count, repeat=false) %}
    {% for j in range(count) %}
    MULT.RC.VE {{'LR11' if loop.first else 'LR0'}} LR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{'SET LR1 CR0' if loop.first else 'INC LR1 1'}}
    {%- if not loop.last %} ; ADD LR5 LR5 {{cr.stride}} ; LD.MULT.CYCLIC LR5 {{cr.in0}} LR0{% else %} ; LD.MULT.CYCLIC LR12 {{cr.sums}} LR0{% endif %} ;;
    {% endfor %}
    MULT.RC.VE LR11 LR13 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR13 1
    {%- if repeat %} ; ADD LR5 LR5 {{cr.stride}} ; LD.MULT.CYCLIC LR5 {{cr.in0}} LR11 ; DEC LR6 1{% else %} ; INC LR1 1{% if pipeline %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR11{% endif %}{% endif %} ;;
    MULT.RC.VE LR0 {{'LR15' if repeat else 'LR1'}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB
    {%- if repeat %} ; INC LR4 1 ; LD.MULT R0 LR4 {{cr.w}} ; ADD LR12 LR12 {{cr.stride}} ; BNE LR6 CR0 next_group
    {%- else %} ; LD.MULT.CYCLIC LR2 {{cr.in1}} LR0{% if pipeline %} ; DEC LR3 1{% endif %}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ; SET LR15 CR0 ;;
    INC LR11 128 ; INC LR15 {{group}} ;;
    SET LR9 CR0 ; SET LR3 {{cr.stride}} ;;
sum_tile:
    SET LR5 LR9 ; {% if s0_k > group %}SUB LR12 LR9 {{cr.stride}}{% else %}SET LR12 LR9{% endif %} ; SET LR6 {{cr.blocks}} ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ;;
{% if s0_k > group %}
sum_blocks:
    {{sum_group(group, true)}}
{% endif %}
    {{sum_group((s0_k - 1) % group + 1)}}
    INC LR9 1 ; DEC LR3 1 ; BNE LR3 CR1 sum_tile ;;
    SET LR9 CR0 ;;
batch:
    SET LR7 CR0 ; SET LR8 {{cr.s0_n}} ;;
channel:
    SET LR3 {{cr.tiles}} ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR11 ;;
tile:
    SET LR4 LR7 ; SET LR5 LR9 ; SET LR6 {{cr.blocks}} ; LD.MULT R1 LR7 {{cr.w}} ;;
# Full tiles enter here directly: the final correction prefetches the next
# tile's first input, and the residual word prefetches its high bias.
bias:
    MULT.EE LR11 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R1 LR4 {{cr.w}} ; SET LR12 LR9 ; INC LR2 1 ;;
    MULT.EE LR11 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{cr.w}} ; SET LR13 LR11{% if pipeline %} ; SET LR5 LR9{% endif %} ;;
{% if s0_k > group %}
next_group:
    {{dot_group(group, true)}}
{% endif %}
    {{dot_group((s0_k - 1) % group + 1)}}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD
    {%- if pipeline %} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; LD.MULT R1 LR7 {{cr.w}} ; SET LR5 LR4 ; SET LR4 LR7 ; SET LR6 {{cr.blocks}} ; BNE LR3 CR0 bias ;;
    {% else %} ; INC LR9 1 ; DEC LR3 1 ; BEQ LR3 CR1 tail ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR11 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    {% endif %}
    ADD LR7 {{'LR5' if pipeline else 'LR4'}} CR1 ; DEC LR8 1 ; BEQ LR8 CR1 batch_end ;;
    SUB LR9 LR9 {{cr.tiles}} ; B channel ;;
batch_end:
    {% if out0_d0 > 1 %}BLT.S LR2 LR10 batch ;;{% endif %}
    HALT ;;
