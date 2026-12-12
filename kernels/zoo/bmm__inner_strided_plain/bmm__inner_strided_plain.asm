{% set chunks = (s2_n + 127) // 128 %}
{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set logits = cr.scratch_qf ~ '.L' %}
{% set exps = cr.scratch_qf ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set stride = cr.steps ~ '.H' %}
{% macro number(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for i in range(30, -1, -1) if n >= 2**i %}
{% if not loop.first %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
{% if (n // 2**i) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro tile(tag, ds, repeat) %}
{{ tag }}:
    SET LR6 LR13 ; SET LR7 LR13 ; SUB LR5 LR4 {{ stride }} ;;
    INC LR7 {{ s0_k - 3 }} ; DEC LR6 1 ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ; ADD LR5 LR5 {{ stride }} ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ; ADD LR5 LR5 {{ stride }} ; INC LR6 1 ;;
{{ tag }}_reduce:
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ; ADD LR5 LR5 {{ stride }} ; INC LR6 1 ; BLT.S LR6 LR7 {{ tag }}_reduce ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ logits }} {{ cr.rowbuf }} LR8 ; INC LR8 1 ; INC LR6 1 {% if repeat %}; INC LR4 1 ; BLT.S LR4 LR15 {{ tag }}{% endif %} ;;
{% endmacro %}
{% macro lut(base) %}
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR8 ; INC LR8 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ; DEC LR9 1 ;;
{{ number('LR12', out0_d0) }}
batch:
    SET LR10 {{ cr.counts }}.L ; SET LR13 CR0 ;;
head:
    SET LR2 LR1 ; SET LR11 {{ cr.counts }}.H ;;
row:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR4 LR3 ; SET LR8 CR0 ;;
    DEC LR8 1 {% if chunks > 1 %}; ADD LR15 LR3 {{ stride }}{% endif %} ;;
{% if chunks > 1 %}
    DEC LR15 2 ;;
{{ tile('full_tile', full, true) }}
{% endif %}
{{ tile('tail_tile', tail, false) }}

    # Reduce the maximum over the quantized logits in this logical row.
    SET LR8 CR0 ; LD.MULT R0 LR0 {{ cr.rowbuf }} ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logits }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} {% if not loop.last %}; LD.MULT R0 LR8 {{ cr.rowbuf }} ; INC LR8 1{% endif %} ;;
{% endfor %}
    INC LR8 1 ; ACTIVATE.QUANTIZE relu {{ cr.one_lane }}.L {{ logits }} {{ cr.rowbuf }} LR8 ;;
    LD.MULT R1 LR8 {{ cr.rowbuf }} ;;
{{ lut(cr.lut_exp2) }}
    SET LR8 CR0 ; LD.MULT R0 LR0 {{ cr.rowbuf }} ; SET LR5 CR0 ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ ds }} {{ logits }} ; ACC.ADD.FIRST {% if not loop.last %}; LD.MULT R0 LR5 {{ cr.rowbuf }} ; INC LR5 1{% endif %} ;;
    MULT.EE LR14 {{ cr.gain }} 0 LR0 {{ ds }} {{ logits }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ exps }} {{ cr.rowbuf }} LR8 ;;
{% if not loop.last %}    INC LR8 1 ;;{% endif %}
{% endfor %}
{{ lut(cr.lut_reciprocal) }}
    SET LR8 CR0 ; LD.MULT R0 LR0 {{ cr.rowbuf }} ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ exps }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} {% if not loop.last %}; LD.MULT R0 LR8 {{ cr.rowbuf }} ; INC LR8 1{% else %}; INC LR8 1 ; ACTIVATE.QUANTIZE reciprocal {{ cr.one_lane }}.L {{ exps }} {{ cr.rowbuf }} LR8{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR8 {{ cr.rowbuf }} ;;
    SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.rowbuf }} LR0 ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ exps }} ; ACC.ADD.FIRST ; INC LR9 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 {% if not loop.last %}; LD.MULT.CYCLIC LR8 {{ cr.rowbuf }} LR0 ; INC LR8 1{% endif %} ;;
{% endfor %}
    ADD LR2 LR2 {{ cr.steps }}.L ; DEC LR11 1 ; BNE LR11 CR1 row ;;
{{ number('LR5', s0_k * chunks) }}
    ADD LR3 LR3 LR5 ; INC LR13 {{ s0_k }} ; DEC LR10 1 ; BEQ LR10 CR1 batch_end ;;
    BLT.S LR13 LR14 head ;;
    SET LR13 CR0 ; INC LR1 1 ; B head ;;
batch_end:
    DEC LR12 1 ; BEQ LR12 CR1 finish ;;
{% set a_next = (in0_d1 * ((in0_d2+127)//128) if in0_d0 > 1 else 0) - (out0_d1-1)*s0_k//128 %}
{% set b_next = ((in1_d2 if in1_d0 > 1 else 0) - out0_d1*s0_k)*chunks %}
{% for reg, delta in [('LR1',a_next), ('LR3',b_next)] %}
{% if delta %}
{{ number('LR5', delta|abs) }}
    {{ 'ADD' if delta > 0 else 'SUB' }} {{ reg }} {{ reg }} LR5 ;;
{% endif %}
{% endfor %}
    B batch ;;
finish:
    HALT ;;
