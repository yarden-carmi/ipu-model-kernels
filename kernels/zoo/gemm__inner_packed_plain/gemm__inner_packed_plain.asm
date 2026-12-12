{% set kc = (k + 127) // 128 %}
{% set slots = ['LR0', 'LR10', 'LR11', 'LR12'] %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.body ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set bd = cr.one ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
{% for bit in range(value.bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD {{reg}} {{reg}} {{reg}} ;;
{% endif %}
{% if (value // 2**bit) % 2 %}    INC {{reg}} 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro weight(step=1) %}LD.MULT R0 LR2 {{cr.w}} ; INC LR2 {{step}}{% endmacro %}
{% macro multiply(slot, first=false) %}
MULT.RC.VV {{slot}} R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR3 {{ds}}
{%- endmacro %}
{% macro add_bias() %}MULT.VE LR0 CR1 0 LR0 {{bd}} {{iq}} ; AGG.SUM.FIRST LR3 {{bd}}{% endmacro %}
{% macro store(mask) %}ACTIVATE.QUANTIZE {{act}} {{mask}} {{oq}} {{cr.out0}} LR5 ; INC LR5 1{% endmacro %}
{% set step = in0_d2 // 128 %}
{% set rem = in0_d2 % 128 %}
{% set run = out0_d3 * (2 if out0_d3 <= 64 and out0_d2 % 2 == 0 else 1) %}
{% set batch_gap = ((in0_d1 + 15) // 16 * 16 - in0_d1) * step %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% if not rem and kc <= 4 and run <= 128 and n % run == 0 %}
{# Keep all input chunks resident while walking the weight channels. #}
{# Unroll complete short rows; for wider rows keep one pipelined group
   under the word budget and carry its setup in the preceding store. #}
{% set unroll = run if run <= 32 else (32 if run % 32 == 0 else (8 if run % 8 == 0 else 1)) %}
    {{number('LR6', run // unroll)}}
    {{number('LR15', in0_d1)}}
    {{number('LR14', run)}}
{% for slot in slots[1:kc] %}
    {{number(slot, 128 * loop.index)}}
{% endfor %}
sample:
    SET LR2 CR0 ; SET LR4 {{cr.n}} ; SET LR8 LR1 ;;
{% if bias %}    DEC LR2 1 ;;
{% endif %}
    DEC LR8 1 ; {{weight()}} ;;
{% for slot in slots[:kc] %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} {{slot}} ; INC LR8 1 ;;
{% endfor %}
row:
    SET LR3 CR0 ; SET LR7 LR6 ;;
    DEC LR3 1 ;;
group:
{% for i in range(unroll) %}
{% if bias %}
    {{add_bias()}} ; INC LR3 1 ; {{weight()}} ;;
{% endif %}
{% for slot in slots[:kc] %}
    {{multiply(slot, loop.first and not bias)}} ; {{weight(2 if loop.last and not bias else 1)}}{% if loop.first and not bias %} ; INC LR3 1{% endif %}{% if loop.last and i == unroll - 1 and run > unroll %} ; DEC LR7 1 ; BNE LR7 CR1 group{% endif %} ;;
{% endfor %}
{% endfor %}
    {{store(tail)}} ; SUB LR4 LR4 LR14{% if run == 128 %} ; SET LR7 LR6 ; BNE LR4 LR14 group{% else %} ; BNE LR4 LR14 row{% endif %} ;;
    BEQ LR5 {{cr.out_last}} done ;;
    INC LR1 {{step}} ; DEC LR15 1 ; BNE LR15 CR1 sample ;;
{% if batch_gap %}
    {{number('LR8', batch_gap)}}
    ADD LR1 LR1 LR8 ;;
{% endif %}
    {{number('LR15', in0_d1)}}
    B sample ;;
{% else %}
{# Stream longer or unaligned dots. The phase table aligns the weights,
   so every input load is a whole row and no input needs repacking. #}
    SET LR3 CR0 ; SET LR7 {{cr.width}} ; SET LR12 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    {{number('LR15', in0_d1)}}
generic_sample:
    SET LR4 {{cr.n}} ; SET LR14 LR11 ;;
dot:
    SET LR2 LR14 ; SET LR8 LR1 ; SET LR9 CR0 ;;
{% if bias %}    DEC LR2 1 ;;
{% endif %}
    DEC LR8 1 ; INC LR9 {{kc}} ; {{weight()}} ;;
{% if rem %}
    {{number('LR6', 128 * kc - k)}}
    BGE.S LR6 LR10 aligned_count ;;
    INC LR9 1 ;;
aligned_count:
{% endif %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ; INC LR8 1 ;;
{% if bias %}
    {{add_bias()}} ; {{weight()}} ;;
{% else %}
    {{multiply('LR0', true)}} ; DEC LR9 1 ; BEQ LR9 CR1 dot_end ;;
    {{weight()}} ; LD.NOP ;;
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ; INC LR8 1 ;;
{% endif %}
chunks:
    {{multiply('LR0')}} ; DEC LR9 1 ; BEQ LR9 CR1 dot_end ;;
    {{weight()}} ;;
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ; INC LR8 1 ; B chunks ;;
dot_end:
    INC LR3 1 ; DEC LR4 1 ; INC LR14 {{kc + (1 if rem else 0) + 1}} ;;
    BNE LR7 CR1 full_check ;;
    INC LR3 0 ;;
    BNE LR3 {{cr.tail_lanes}} next_dot ;;
    {{store(tail)}} ; SET LR7 {{cr.width}} ; SET LR3 CR0 ;;
    BEQ LR5 {{cr.out_last}} done ;;
    B next_dot ;;
full_check:
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BNE LR3 LR6 next_dot ;;
    {{store(ds)}} ; DEC LR7 1 ; SET LR3 CR0 ;;
next_dot:
    BNE LR4 CR0 dot ;;
    DEC LR15 1 ; BEQ LR15 CR1 batch_end ;;
    INC.MODP2 LR13 CR1 4 ;;
    BEQ LR13 CR0 next_group ;;
{% if step %}
    INC LR1 {{step}} ;;
{% endif %}
{% if rem %}
    SET LR8 LR10 ; INC LR10 {{rem}} ; ADD LR11 LR11 {{cr.phase_rows}} ;;
    INC.MODP2 LR10 CR0 7 ;;
    BGE.S LR10 LR8 generic_sample ;;
    INC LR1 1 ;;
{% endif %}
    B generic_sample ;;
batch_end:
    {{number('LR15', in0_d1)}}
next_group:
    ADD LR12 LR12 {{cr.group_rows}} ; SET LR13 CR0 ; SET LR10 CR0 ;;
    SET LR1 LR12 ; SET LR11 CR0 ; B generic_sample ;;
{% endif %}
done:
    HALT ;;
