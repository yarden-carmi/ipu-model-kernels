{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% set full = cr.lanes ~ '.L' %}
{% set tail = cr.lanes ~ '.H' %}
{% macro mul(scale, fmt) %}MULT.VE LR0 {{ scale }} 0 LR0 {{ full }} {{ fmt }}{% endmacro %}
{% macro max_piece(slot, scale='CR1') %}MULT.RC.VE {{ slot }} {{ scale }} 0 LR0 {{ full }} {{ q }}{% endmacro %}
{% macro residual(slot, next_slot) %}
    {{ max_piece(slot) }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.work }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} {{ next_slot }} ;;
{% endmacro %}
{% macro reduce(label, op, fmt, base, start, pos, step) %}
    SET {{ pos }} {{ start }} ; SUB LR5 LR12 CR1 ; LD.MULT R0 {{ pos }} {{ base }} ;;
    {{ mul('CR1',fmt) }} ; ACC.{{ op }}.FIRST ; ADD {{ pos }} {{ pos }} {{ step }} ; LD.MULT R0 {{ pos }} {{ base }} ;;
    BEQ LR5 CR1 {{ label }}_last ;;
    DEC LR5 1 ;;
{{ label }}_more:
    {{ mul('CR1',fmt) }} ; ACC.{{ op }} ; ADD {{ pos }} {{ pos }} {{ step }} ; LD.MULT R0 {{ pos }} {{ base }} ; DEC LR5 1 ; BGT.S LR5 CR1 {{ label }}_more ;;
{{ label }}_last:
    {{ mul('CR1',fmt) }} ; ACC.{{ op }} ;;
{% endmacro %}

    SET LR0 CR0 ;;
    SET LR9 CR0 ; SET LR8 CR0 ; SET LR3 CR0 ;;
    BEQ LR12 CR1 batch ;;
    SET LR4 CR0 ; INC LR9 128 ;;
    DEC LR4 1 ; SET LR14 CR1 ; SET LR7 CR1 ;;
    INC LR14 8 ; BGE.S LR7 LR12 lut ;;
count_octaves:
    ADD LR7 LR7 LR7 ; INC LR14 4 ;;
    BLT.S LR7 LR12 count_octaves ;;
lut:
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR4 ;;
    LD.MULT R1 LR4 {{ cr.work }} ;;
batch:
    SET LR13 LR11 ;;
tile:
    BEQ LR12 CR1 singleton ;;
    {# Each lane owns its column; LR12 supplies the reduction length and
       LR10 the physical row stride, including the padded column tail. #}
    {{ reduce('max', 'MAX', qi, cr.in0, 'LR8', 'LR4', 'LR10') }}
    {# Preserve small per-column maxima even when a neighboring column
       sets a much larger shared scale. Each pass re-encodes the residual
       with its own scale. The scratch row is reusable after the cyclic load. #}
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    SET LR6 CR1 ; ADD LR7 LR9 LR9 ;;
    {{ residual('LR0', 'LR9') }}
    {{ residual('LR9', 'LR7') }}
    SET LR4 LR8 ; SET LR5 LR12 ; SET LR6 LR14 ;;
exp_loop:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul(cr.log2e,qi) }} ; ACC.ADD.FIRST ; ADD LR4 LR4 LR10 ;;
{% for slot in ('LR0', 'LR9', 'LR7') %}
    {{ max_piece(slot, cr.log2e) }} ; ACC.SUB ;;
{% endfor %}
    MULT.EE LR9 CR1 0 LR0 {{ full }} {{ u }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR6 ; DEC LR5 1 ;;
    INC LR6 1 ; BGT.S LR5 CR0 exp_loop ;;
    {# Accumulate the shifted exponentials without re-quantizing partial sums. #}
    {{ reduce('sum', 'ADD', u, cr.work, 'LR14', 'LR6', 'CR1') }}
    SET LR5 CR1 ;;
    INC LR5 1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR5 ;;
    SET LR4 CR0 ;;
    INC LR4 5 ;;
octave:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ mul('CR1',u) }} ; ACC.ADD.FIRST ;;
{% for n in (31,16) %}
{% for j in range(n) %}
    {{ mul('CR1',u) }} ; ACC.ADD ;;
{% endfor %}
{% endfor %}
{% for j in range(7) %}
{% for k in range(6) %}
    MULT.EE LR9 CR1 0 LR0 {{ full }} {{ u }} ; ACC.SUB {% if j >= 3 and k == 5 %}; ACTIVATE.QUANTIZE relu6 {{ full }} {{ u }} {{ cr.work }} LR4 ;; INC LR4 1{% endif %} ;;
{% endfor %}
{% endfor %}
    {{ mul(cr.half,u) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR5 ; BLT.S LR4 LR14 octave ;;
    SET LR4 CR0 ;;
    INC LR4 5 ; ADD LR7 LR9 LR9 ;;
{% for slot in ('LR0', 'LR9', 'LR7') %}
    {{ max_piece(slot) }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR4 {{ cr.work }} ;;
log:
{% for j in range(4) %}
    INC LR4 1 ; {{ mul(cr['w' ~ j],u) }} ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.work }} ;;
{% endfor %}
    BLT.S LR4 LR14 log ;;
    B store ;;
singleton:
    {# LSE over one row is the input itself, with no approximation. #}
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    {{ mul('CR1',qi) }} ; ACC.ADD.FIRST ;;
store:
    DEC LR13 1 ;;
    BEQ LR13 CR0 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR8 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ qo }} {{ cr.out0 }} LR3 ; DEC LR15 1 ;;
    BEQ LR15 CR0 exit ;;
    INC LR3 1 ; INC LR8 1 ; ADD LR8 LR8 LR2 ;;
    SUB LR8 LR8 LR11 ; B batch ;;
exit:
    HALT ;;
