{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set pair = cr.ds0 ~ '.L' %}
{% set single = cr.ds0 ~ '.H' %}
{% set h = out0_d2 %}
{% set width = out0_d3 %}
{% set pack = 4 if 16 < width <= 32 else 2 %}
{% set full = cr.full ~ '.L' if width > 64 or pack == 4 else pair %}
{% set gate = act_out0 == 'hardswish' and pack == 2 and h * width > 1 %}
{% set groups = (h + pack - 1) // pack %}
{% macro imm(r, value) %}
    SET {{r}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro mac(op, extra='') %}
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{iq}} ; ACC.{{op}} {{extra}} ;;
{% endmacro %}
{% macro vector(op, extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.{{op}} {{extra}} ;;
{% endmacro %}
{% macro gemm(label) %}
    SET LR4 LR2 ; SET LR7 LR5 ; LD.MULT.CYCLIC LR0 {{cr.neg}} LR0 ;;
    SET LR8 CR0 ; LD.MULT R0 LR7 {{cr.w}} ;;
    {{mac('ADD.FIRST', '; INC LR7 1 ; LD.MULT R0 LR7 ' ~ cr.w)}}
    {% for d in range(2) %}{{mac('ADD', '; INC LR7 1 ; LD.MULT R0 LR7 ' ~ cr.w)}}{% endfor %}
    {{mac('ADD', '; INC LR7 1 ; LD.MULT.CYCLIC LR4 ' ~ cr.in0 ~ ' LR0')}}
    LD.MULT R0 LR7 {{cr.w}} ;;
    {{imm('LR11', k - 1)}}
tap_{{label}}:
    {% for d in range(3) %}{{mac('ADD', '; INC LR7 1 ; LD.MULT R0 LR7 ' ~ cr.w)}}{% endfor %}
    {{mac('ADD', '; INC LR7 1 ; ADD LR4 LR4 ' ~ cr.instep ~ ' ; LD.MULT.CYCLIC LR4 ' ~ cr.in0 ~ ' LR0')}}
    INC LR8 1 ; LD.MULT R0 LR7 {{cr.w}} ; BLT.S LR8 LR11 tap_{{label}} ;;
{% endmacro %}
{% macro gate_product(ds, sq, compensate) %}
    {{vector('MAX', '; INC LR7 1 ; LD.MULT R0 LR7 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ sq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    {{vector('ADD', '; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ sq ~ ' ' ~ cr.tmp ~ ' LR7')}}
    {{vector('SUB', '; LD.MULT R0 LR0 ' ~ cr.tmp)}}
    {% for d in range(2) %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{sq}} ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.tmp}} LR7 ;;
    {% if loop.first %}LD.MULT R0 LR7 {{cr.tmp}} ;;{% endif %}
    {% endfor %}
    DEC LR7 2 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.VE LR0 {{cr.sixth}} 0 LR0 {{full}} {{sq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.tmp}} LR7 ; LD.MULT R0 LR0 {{cr.tmp}} ;;
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    {% for d in range(3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{sq}} ; ACC.{{'ADD.FIRST' if loop.first else 'ADD'}} {% if not compensate and not loop.last %}; INC LR7 1 ; LD.MULT R0 LR7 {{cr.tmp}}{% endif %} ;;
    {% if compensate %}
    MULT.VE LR0 {{cr.tiny}} 0 LR0 {{full}} {{sq}} ; ACC.SUB {% if not loop.last %}; INC LR7 1 ; LD.MULT R0 LR7 {{cr.tmp}}{% endif %} ;;
    {% endif %}
    {% endfor %}
{% endmacro %}
{% macro activate(ds, label) %}
{% if act_out0 == 'hardsigmoid' %}
    SET LR7 CR0 ;;
    INC LR7 2 ; LD.MULT R0 LR7 {{cr.neg}} ;;
    {{vector('ADD', '; ACTIVATE.QUANTIZE relu6 ' ~ full ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    {{vector('ADD.FIRST', '; LD.MULT R0 LR7 ' ~ cr.neg)}}
    {{vector('SUB')}}
{% elif act_out0 == 'hardswish' %}
    SET LR7 CR0 ;;
    INC LR7 1 ; LD.MULT R0 LR7 {{cr.neg}} ;;
{% if gate %}
    {% if width <= 64 %}
    BEQ {{oq}} LR15 gate_wide_{{label}} ;;
    {% endif %}
    {{gate_product(ds, cr.full ~ '.H', true)}}
    {% if width <= 64 %}
    B gate_join_{{label}} ;;
gate_wide_{{label}}:
    {{gate_product(ds, cr.full ~ '.L', false)}}
gate_join_{{label}}:
    {% endif %}
{% else %}
    {{vector('MAX')}}
{% endif %}
{% endif %}
{% endmacro %}
{% macro store(ds, base=cr.out0, ptr='LR3') %}
    ACTIVATE.QUANTIZE {{'identity' if gate else 'generic'}} {{ds}} {{oq}} {{base}} {{ptr}} ;;
{% endmacro %}
{% macro second(ds, count) %}
    {{store(full, cr.tmp, 'LR0')}}
    LD.MULT R0 LR0 {{cr.tmp}} ; SET LR12 LR15 ;;
    ADDBI LRD12 252 ;;
    SET LR13 LR15 ;;
    SET LR10 LR12 ; SET LR11 LR13 ;;
    ADDBI LRD10 {{2 * width}} ;;
    {% for i in range((count + 7) // 8) %}
    {% set rem = count % 8 if loop.last else 0 %}
    {% if rem %}
    {# Shift lists so the final valid elements occupy the high bytes. #}
    ADDBI LRD10 {{256 - (8 - rem)}} ; ADDBI LRD12 {{256 - (8 - rem)}} ;;
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{oq}} ; ACC.RESHAPE LRD10 LRD12 {{8 - rem if rem else 0}} ;;
    {% if not loop.last %}ADDBI LRD10 8 ; ADDBI LRD12 8 ;;{% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
{% macro output(rows, label) %}
    {{activate(single if rows == 1 else pair, label)}}
    {{store(single if rows == 1 else pair)}}
    INC LR3 1 ;;
    {% if pack == 4 and rows > 2 %}
    {{second(single if rows == 3 else pair, (rows - 2) * width)}}
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR7 CR0 ; LD.LUT 0 {{cr.lut}} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{i}} {{cr.lut}} LR7 ;;
{% endfor %}
    {{imm('LR14', in0_d0)}}
batch:
    SET LR5 CR0 ; SET LR6 CR0 ;;
channel:
    SET LR2 LR1 ;;
    {{imm('LR9', groups)}}
group:
    {{gemm('first')}}
{% if width <= 64 %}
    {% if h % pack and groups > 1 %}BEQ LR9 CR1 tail ;;{% endif %}
    {{output(h % pack if groups == 1 and h % pack else pack, 'normal')}}
    {% if h % pack and groups > 1 %}
    B group_end ;;
tail:
    {{output(h % pack, 'tail')}}
    {% endif %}
{% else %}
    {% if h % 2 %}BEQ LR9 CR1 wide_tail ;;{% endif %}
    {{activate(full, 'wide_first')}}
    {{store(full)}}
    INC LR2 1 ; INC LR3 1 ;;
    {{gemm('second')}}
    {{activate(pair, 'wide_second')}}
    {{store(pair)}}
    INC LR3 1 ;;
    {% if h % 2 %}
    B group_end ;;
wide_tail:
    {{activate(single, 'wide_tail')}}
    {{store(single)}}
    INC LR3 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{oq}} {{cr.out0}} LR3 ;;
    INC LR3 1 ;;
    {% endif %}
{% endif %}
group_end:
    INC LR2 1 ; DEC LR9 1 ; BNE LR9 CR1 group ;;
    {{imm('LR8', ((n - 1) // 128) * 4 * (k + 1))}}
    BNE LR5 LR8 channel_next ;;
    {{imm('LR8', (n - 1) % 128)}}
    BEQ LR6 LR8 batch_end ;;
channel_next:
    INC LR6 1 ;;
    {{imm('LR8', 128)}}
    BEQ LR6 LR8 next_tile ;;
    B channel ;;
next_tile:
    {{imm('LR8', 4 * (k + 1))}}
    SET LR6 CR0 ; ADD LR5 LR5 LR8 ; B channel ;;
batch_end:
    ADD LR1 LR1 {{cr.batchstep}} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
