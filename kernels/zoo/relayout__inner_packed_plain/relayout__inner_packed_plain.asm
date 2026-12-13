{# Packed pairs of channels are gathered from their respective pixel planes. #}
{% macro phase(tag, vert, offset) %}
    SET LR1 LR12 ; SET LR2 LR13 ; SET LR3 CR0 ;;
    {% if offset %}ADD LR2 LR2 {{cr.outstep}} ;;{% endif %}
    DEC LR2 1 ;;
{% if in0_d1 // 2 %}
{% if in0_d1 <= 32 %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
{% for pair in range(in0_d1 // 2) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.STRIDE 64 off {{vert}} LR0 ; LD.MULT R0 LR1 {{cr.in0}} ; ADD LR1 LR1 {{cr.plane}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.STRIDE 64 off {{vert}} LR14 ; ADD LR1 LR1 {{cr.plane}} ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; {% if not loop.last or in0_d1 % 2 %}LD.MULT R0 LR1 {{cr.in0}} ;{% endif %} ;;
{% endfor %}
{% else %}
channel_{{tag}}:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.STRIDE 64 off {{vert}} LR0 ; LD.MULT R0 LR1 {{cr.in0}} ; ADD LR1 LR1 {{cr.plane}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.STRIDE 64 off {{vert}} LR14 ; ADD LR1 LR1 {{cr.plane}} ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.channels}} channel_{{tag}} ;;
{% endif %}
{% endif %}
{% if in0_d1 % 2 %}
{% if in0_d1 > 32 or in0_d1 == 1 %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.STRIDE 64 off {{vert}} LR0 ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% if in0_d1 % 4 in [1, 2] %}
    ACTIVATE.QUANTIZE identity {{cr.empty}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR14 CR0 ;;
    INC LR14 2 ;;
batch:
    SET LR11 CR0 ; SET LR12 LR8 ; SET LR13 LR9 ;;
{% if in0_d2 // 2 %}
pixels:
    {{phase('a', 'on', false)}}
    {{phase('b', 'on_inv', true)}}
    ADD LR13 LR13 {{cr.outstep}} ;;
    INC LR12 1 ; ADD LR13 LR13 {{cr.outstep}} ; INC LR11 1 ; BLT.S LR11 {{cr.rows}} pixels ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{phase('last', 'on', false)}}
{% endif %}
    ADD LR8 LR8 {{cr.batchstep}} ; ADD LR9 LR9 LR15 ; INC LR10 1 ; BLT.S LR10 {{cr.batches}} batch ;;
    HALT ;;
