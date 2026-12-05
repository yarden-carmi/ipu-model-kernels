{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set p = 2 if cout % 128 else 1 %}
{% set ip = 2 if in0_d3 <= 64 else 1 %}
{% set blocks = (p * cout + 127) // 128 %}
{% macro offset(reg, v) %}
{% for n in range(0, v|abs, 255) %}{{ 'INC' if v > 0 else 'DEC' }} {{reg}} {{ [255, v|abs-n]|min }} ;;{% endfor %}
{% endmacro %}
{% macro tap(ky, kx, half, block) %}
    SET LR4 LR2 ; SET LR5 LR3 ; SET LR10 LR8 ;;
    SET LR11 LR1 ;;
    {% if ky == 0 %}DEC LR11 1 ;;{% elif ky == 2 %}INC LR11 1 ;;{% endif %}
    {{ offset('LR10', kx - 1 + half * stride) }}
    BLT.S LR11 CR0 skip_{{block}}_{{ky}}_{{kx}}_{{half}} ;;
    BGE.S LR11 {{cr.height}} skip_{{block}}_{{ky}}_{{kx}}_{{half}} ;;
    BLT.S LR10 CR0 skip_{{block}}_{{ky}}_{{kx}}_{{half}} ;;
    BGE.S LR10 {{cr.width}} skip_{{block}}_{{ky}}_{{kx}}_{{half}} ;;
    {% if ip == 2 and ky != 1 %}
    {% if ky == 0 %}
    BNE LR3 CR0 prev_same_{{block}}_{{ky}}_{{kx}}_{{half}} ;;
    DEC LR4 1 ; INC LR5 {{in0_d3}} ; B prev_done_{{block}}_{{ky}}_{{kx}}_{{half}} ;;
    prev_same_{{block}}_{{ky}}_{{kx}}_{{half}}: DEC LR5 {{in0_d3}} ;;
    prev_done_{{block}}_{{ky}}_{{kx}}_{{half}}:
    {% else %}
    BEQ LR3 CR0 next_same_{{block}}_{{ky}}_{{kx}}_{{half}} ;;
    INC LR4 1 ; DEC LR5 {{in0_d3}} ; B next_done_{{block}}_{{ky}}_{{kx}}_{{half}} ;;
    next_same_{{block}}_{{ky}}_{{kx}}_{{half}}: INC LR5 {{in0_d3}} ;;
    next_done_{{block}}_{{ky}}_{{kx}}_{{half}}:
    {% endif %}
    {% elif ip == 1 and ky != 1 %}{{ 'DEC' if ky == 0 else 'INC' }} LR4 1 ;;{% endif %}
    ADD LR5 LR5 LR10 ; SET LR7 CR1 ;;
    loop_{{block}}_{{ky}}_{{kx}}_{{half}}:
    LD.MULT R0 LR4 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR6 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 LR5 0 LR14 {{full}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR15 ; INC LR6 1 ;;
    MULT.RC.VE LR15 LR5 0 LR14 {{full}} {{qi}} ; ACC.ADD ; ADD LR4 LR4 {{cr.channel_rows}} ; INC LR7 1 ; INC LR6 1 ; BLT.S LR7 {{cr.channels}} loop_{{block}}_{{ky}}_{{kx}}_{{half}} ;;
    B done_{{block}}_{{ky}}_{{kx}}_{{half}} ;;
    skip_{{block}}_{{ky}}_{{kx}}_{{half}}:
    {{offset('LR6', 2 * cin)}}
    done_{{block}}_{{ky}}_{{kx}}_{{half}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR0 1 ; SET LR3 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR14 CR0 ;;
y_loop:
    SET LR8 CR0 ; SET LR9 CR0 ;;
x_loop:
    SET LR6 CR0 ; SET LR13 CR0 ;;
block_loop:
{% set b = 0 %}
{% if bias %}
    LD.MULT R1 LR6 {{cr.weights}} ;;
    MULT.VE LR15 CR1 0 LR14 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT R1 LR6 {{cr.weights}} ; INC LR6 1 ;;
    MULT.VE LR15 CR1 0 LR14 {{full}} {{qi}} ; ACC.ADD ; INC LR6 1 ;;
{% else %}
    MULT.EE LR15 CR0 0 LR14 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR6 2 ;;
{% endif %}
    {% for ky in range(3) %}{% for kx in range(3) %}{% for half in range(p) %}{{tap(ky,kx,half,b)}}{% endfor %}{% endfor %}{% endfor %}
    INC LR0 1 ;;
{% if blocks > 1 and (p * cout) % 128 %}
    BEQ LR13 {{cr.last_block}} last_store ;;
    ACTIVATE.QUANTIZE identity {{full}} {{qo}} {{cr.out0}} LR0 ; B stored ;;
last_store:
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{qo}} {{cr.out0}} LR0 ;;
stored:
{% else %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{qo}} {{cr.out0}} LR0 ;;
{% endif %}
    INC LR13 1 ;;
    BLT.S LR13 {{cr.blocks}} block_loop ;;
    {{offset('LR8', p * stride)}}
    {{offset('LR9', p)}}
    BLT.S LR9 {{cr.out_width}} x_loop ;;
    {{offset('LR1', stride)}}
{% if ip == 1 %}
    {{offset('LR2', stride)}}
{% elif stride == 2 %}
    INC LR2 1 ;;
{% else %}
    BEQ LR3 CR0 even_y ;;
    SET LR3 CR0 ; INC LR2 1 ; B next_y ;;
even_y: INC LR3 {{in0_d3}} ;;
next_y:
{% endif %}
    BLT.S LR1 {{cr.height}} y_loop ;;
    HALT ;;
