{% set chunks = (in0_d3 + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qp = cr.qf_position ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro mac(src, acc='ACC.ADD', extra='') %}
    MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{qi}} ; {{acc}} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 {{extra}} ;;
{% endmacro %}
{% macro store(ds) %}
    SET LR12 LR2 ; ACTIVATE.QUANTIZE {{act}} {{ds}} {{qo}} {{cr.out0}} LR12 ; INC LR2 1 ;;
{% endmacro %}
{% macro token_loop(tag, end) %}
{{tag}}:
    SET LR11 {{cr.blocks}} ;;
{{tag}}_block:
    LD.MULT R0 LR2 {{cr.position}} ; DEC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qp}} ; ACC.ADD.FIRST ;;
{% if out0_d2 % 128 and out0_d2 > 128 %}
    BEQ LR11 CR0 {{tag}}_tail ;;
    {{store(full)}}
    B {{tag}}_block ;;
{{tag}}_tail:
{% endif %}
    {{store(tail)}}
    BLT.S CR0 LR11 {{tag}}_block ;;
    BLT.S LR2 {{end}} {{tag}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 {{s0_cin * s0_kh - 1}} ; INC LR14 128 ;;
    {{token_loop('cls', cr.blocks)}}
patch_y:
    SET LR5 CR0 ; SET LR6 LR3 ; SET LR7 CR0 ;;
patch_x:
    SET LR1 CR0 ; SET LR11 {{cr.blocks}} ;;
block:
    LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; SET LR8 LR6 ; SET LR9 CR0 ;;
    {{mac('CR1', 'ACC.ADD.FIRST')}}
    {{mac('CR1')}}
tap_row:
    SET LR10 LR7 ; LD.MULT R0 LR8 {{cr.in0}} ;;
{% for k in range(s0_kw) %}
    {{mac('LR10', extra='; INC LR8 ' ~ chunks if loop.first else '; INC LR10 1')}}
    {% if k % 4 != 3 and k % 16 != 13 %}{{mac('LR10', extra='; INC LR9 1 ; BLT.S LR9 LR13 tap_row' if loop.last else '')}}{% elif loop.last %}INC LR9 1 ; BLT.S LR9 LR13 tap_row ;;{% endif %}
{% endfor %}
    LD.MULT R0 LR2 {{cr.position}} ; DEC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qp}} ; ACC.ADD ;;
{% if out0_d2 % 128 and out0_d2 > 128 %}
    BEQ LR11 CR0 patch_tail ;;
    {{store(full)}}
    B block ;;
patch_tail:
{% endif %}
    {{store(tail)}}
    BLT.S CR0 LR11 block ;;
    INC LR5 1 ; INC LR7 {{s0_stride}} ;;
    BGE.S LR5 {{cr.nx}} next_y ;;
    BLT.S LR7 LR14 patch_x ;;
    SET LR7 CR0 ; INC LR6 1 ; B patch_x ;;
next_y:
{% for offset in range(0, chunks * in0_d1 * s0_stride, 255) %}
    INC LR3 {{[255, chunks * in0_d1 * s0_stride - offset] | min}} ;;
{% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 {{cr.ny}} patch_y ;;
    BGE.S LR2 {{cr.out_rows}} done ;;
    {{token_loop('detection', cr.out_rows)}}
done:
    HALT ;;
