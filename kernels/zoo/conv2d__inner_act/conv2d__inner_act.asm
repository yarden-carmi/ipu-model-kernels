{% set ip = 1 %}
{% set op = 2 if out0_d3 <= 64 and out0_d2 % 2 == 0 else 1 %}
{% set span = 1 + (ip + 1) // ip %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set reuse = stride == 1 and cin == groups == cout and ip == op and ip > 1 and in0_d2 == out0_d2 and out0_d2 % op == 0 %}
{% set wide = stride == 2 and cin == groups == cout and out0_d3 <= 64 and out0_d3 % 4 == 0 and in0_d2 >= 8 and in0_d2 % 4 == 0 and op == 2 %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% if wide %}
{% set prefix = 64 - out0_d3 %}
{# Two scanlines share a packed store. Carry the lower halo into the next
   scanline in the cyclic window, and keep the folded coefficients resident. #}
{% macro line(top, bottom, first=false) %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR5 LR9 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR9 ; INC LR3 1 ;;
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ADD {{ 'LR8 LR9' if first else 'LR6 ' ~ top }} LR7 ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} {{ bottom }} ;;
    {% for ky in range(1 if first else 0, 3) %}
    {% set idx = 'LR8' if ky == 1 else 'LR6' %}
    {% for dx in range(3) %}
    {% set mask = 'LR11' if dx == 0 else 'LR0' %}
    MULT.RC.VE {{ idx }} LR5 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ; DEC LR5 {{ 124 if first and ky == 1 and dx == 0 else 127 }} {% if dx %}; INC {{ idx }} 1 {% endif %} ;;
    MULT.RC.VE {{ idx }} LR5 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 128 {% if dx == 2 and ky < 2 %}; ADD {{ 'LR8 LR9' if ky == 0 else 'LR6 ' ~ bottom }} LR7 {% endif %}{% if dx == 2 and ky == 2 %}; ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ qo }} {{ cr.scan }} {{ 'LR0' if bottom == 'LR10' else 'LR11' }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}
{% macro pair(first=false) %}
    {{ line('LR0', 'LR10', first) }}
    {{ line('LR10', 'LR0') }}
    {% if out0_d3 % 8 or prefix > 32 %}
    SET LR12 {{ cr.v12 }} ; SET LR13 {{ cr.v13 }} ; SET LR14 {{ cr.v14 }} ;;
    SET LR15 {{ cr.v15 }} ;;
    {% endif %}
    LD.MULT.CYCLIC LR0 {{ cr.scan }} LR9 ; SET LR8 LR9 ; SET LR6 CR1 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.STRIDE 64 on off LR0 ; LD.MULT.CYCLIC LR11 {{ cr.scan }} LR9 {% if prefix %}; INC LR8 {{ 2 * prefix }} {% endif %}; INC LR6 1 ;;
    {% macro finish() %}
    ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 {% if not first %}; BLT.S LR3 LR4 wide_pair {% endif %}
    {%- endmacro %}
    {% if out0_d3 % 8 == 0 and prefix <= 32 %}
    MULT.RC.VE LR8 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.STRIDE 64 on off LR6 {% if not prefix %}{{ finish() }}{% endif %} ;;
    {% for block in range(prefix // 8) %}
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD12 LRD14 0 {% if not loop.first %}; ADDBI LRD12 16 ; ADDBI LRD14 8 {% endif %}{% if loop.last %}{{ finish() }}{% endif %} ;;
    {% endfor %}
    {% else %}
    {# The second scanline can start at an arbitrary packed lane. Gather
       directly from the even columns, overlapping the final four if needed. #}
    {% for block in range((out0_d3 + 7) // 8) %}
    {% set step = 4 if loop.last and out0_d3 % 8 else 8 %}
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD12 LRD14 0 {% if not loop.first %}; ADDBI LRD12 {{ 2 * step }} ; ADDBI LRD14 {{ step }}{% endif %}{% if loop.last %}{{ finish() }}{% endif %} ;;
    {% endfor %}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.stepc }} ; SET LR9 CR0 ;;
    INC LR9 128 ; SET LR7 CR0 ; SET LR11 CR1 ;;
    ADD LR10 LR9 LR9 ; DEC LR1 1 ; DEC LR7 1 ;;
    DEC LR3 1 ; DEC LR4 1 ; DEC LR2 1 ;;
    SET LR12 {{ cr.v12 }} ; SET LR13 {{ cr.v13 }} ; SET LR14 {{ cr.v14 }} ;;
    SET LR15 {{ cr.v15 }} ;;
wide_channel:
    LD.MULT R0 LR2 {{ cr.weights }} ; INC LR2 1 ;;
    LD.MULT R1 LR2 {{ cr.weights }} ; INC LR2 1 ;;
    {{ pair(true) }}
wide_pair:
    {{ pair() }}
    ADD LR4 LR4 {{ cr.stepc }} ; BLT.S LR1 {{ cr.limit }} wide_channel ;;
    HALT ;;
{% else %}

{# Each coefficient row is a horizontal stencil on one packed source row.
   Aggregate it straight into its final output pixel, without quantizing partials. #}
{% macro source(tag, s, slot='LR0', single=false) %}
    BLT.S LR9 CR0 skip_{{ tag }}_{{ s }} ;;
    {% if reuse %}
    BGE.S LR9 {{ cr.stepc }} skip_{{ tag }}_{{ s }} ;;
    {% else %}
    ADD LR12 LR10 LR9 ; BGE.S LR9 {{ cr.stepc }} skip_{{ tag }}_{{ s }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    {% endif %}
    LD.MULT R0 LR11 {{ cr.weights }} ; SET LR12 LR7 ;;
    {% if single %}DEC LR8 1 ;;{% endif %}
x_{{ tag }}_{{ s }}:
    {% if single %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR12 1 ; INC LR11 2 ; LD.MULT R0 LR11 {{ cr.weights }} ; BLT.S LR12 LR8 x_{{ tag }}_{{ s }} ;;
    {% else %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR12 1 ; LD.MULT R1 LR11 {{ cr.weights }} ; INC LR11 1 ;;
    MULT.RC.VV {{ slot }} R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; BLT.S LR12 LR8 x_{{ tag }}_{{ s }} ; LD.MULT R0 LR11 {{ cr.weights }} ; INC LR11 1 ;;
    {% endif %}
    {% if single %}INC LR8 1 ;;{% endif %}
    {% if s + 1 < span %}INC LR9 1 ; B after_{{ tag }}_{{ s }} ;;{% else %}
    B after_{{ tag }}_{{ s }} ;;
    {% endif %}
skip_{{ tag }}_{{ s }}:
    INC LR11 {{ out0_d3 }} {% if s + 1 < span %}; INC LR9 1{% endif %} ;;
    INC LR11 {{ out0_d3 }} ;;
after_{{ tag }}_{{ s }}:
{% endmacro %}

{% macro pixel_row(tag, lane) %}
    {% if reuse %}
    {% set j = lane // out0_d3 %}
    {% set p = (j - 1) % ip %}
    SET LR7 CR0 ; SET LR11 LR2 ; SET LR9 LR4 ;;
    INC LR11 2 {% if j %}; INC LR9 1{% endif %} ;;
    {% for i in range(p) %}ADD LR11 LR11 {{ cr.v14 }} ;;{% endfor %}
    {% else %}
    SET LR7 CR0 ; SET LR10 LR3 ; SET LR11 LR5 ;;
    {% endif %}
    {% if lane %}INC LR7 {{ lane - 1 }}{% else %}DEC LR7 1{% endif %} ;;
    SET LR8 LR7 ;;
    INC LR8 {{ out0_d3 }} ;;
ci_{{ tag }}:
    {% if reuse %}
    {% for s in range(1 + (p + 2) // ip) %}
    {{ source(tag, s, ['LR6', 'LR0', 'LR14'][(1 if j else 0) + s], (j == 0 and s == 0) or (j == ip - 1 and s == 1)) }}
    {% endfor %}
    {% else %}
    SET LR9 LR4 ;;
    {% for s in range(span) %}{{ source(tag, s) }}{% endfor %}
    {% if cin > groups %}
    ADD LR10 LR10 {{ cr.stepc }} ;;
    BLT.S LR10 LR14 ci_{{ tag }} ;;
    {% endif %}
    {% if stride // ip %}INC LR4 {{ stride // ip }} ;;{% endif %}
    {% if stride % ip %}
    INC LR6 {{ stride % ip }} ; ADD LR5 LR5 {{ cr.v14 }} ;;
    {% if stride % ip == 2 %}ADD LR5 LR5 {{ cr.v14 }} ;;{% endif %}
    SET LR12 CR0 ;;
    INC LR12 {{ ip }} ;;
    BLT.S LR6 LR12 phase_ok_{{ tag }} ;;
    INC LR4 1 ; DEC LR6 {{ ip }} ;;
    {% for i in range(ip) %}SUB LR5 LR5 {{ cr.v14 }} ;;{% endfor %}
phase_ok_{{ tag }}:
    {% endif %}
    {% endif %}
{% endmacro %}

{% macro output(tag, count, ds) %}
    {% if reuse %}
    {# Keep the three packed rows resident across all output phases. #}
    ADD LR10 LR3 LR4 ; SET LR9 LR4 ; BLT.S LR4 CR0 prev_done_{{ tag }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR6 ;;
prev_done_{{ tag }}:
    INC LR10 1 ; INC LR9 2 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; BGE.S LR9 {{ cr.stepc }} next_done_{{ tag }} ;;
    INC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR14 ;;
next_done_{{ tag }}:
    {% endif %}
    LD.MULT R0 LR2 {{ cr.weights }} ; ADD LR12 LR2 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R1 LR12 {{ cr.weights }} ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    MULT.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    {% for j in range(count) %}{{ pixel_row(tag ~ j, j * out0_d3) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 {% if reuse %}; INC LR4 1{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    {% if reuse %}
    SET LR6 CR0 ; SET LR14 CR0 ;;
    INC LR6 128 ; INC LR14 255 ;;
    INC LR14 1 ;;
    {% endif %}
channel:
    {% if cin > groups %}ADD LR14 LR3 {{ cr.v12 }} ;;{% endif %}
    {% if reuse %}
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
    {% else %}
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR5 LR2 ;;
    DEC LR4 1 ; INC LR6 {{ ip - 1 }} ; INC LR5 2 ;;
    {% for p in range(ip - 1) %}ADD LR5 LR5 {{ cr.v14 }} ;;{% endfor %}
    {% endif %}
    {% set rows = (out0_d2 + op - 1) // op %}
    {% if rows > 1 or out0_d2 % op == 0 %}
    INC LR13 {{ out0_d2 // op }} ;;
packed:
    {{ output('body', op, cr.tail) }}
    BLT.S LR1 LR13 packed ;;
    {% endif %}
    {% if out0_d2 % op %}
    {{ output('tail', out0_d2 % op, cr.tail) | replace(cr.tail ~ '.L', cr.tail ~ '.H') }}
    INC LR13 1 ;;
    {% endif %}
    ADD LR2 LR2 {{ cr.v15 }} ; INC LR15 1 ; BGE.S LR1 {{ cr.limit }} done ;;
    BLT.S LR15 {{ cr.v13 }} channel ;;
    ADD LR3 LR3 {{ cr.v12 }} ; SET LR15 CR0 ; B channel ;;
done:
    HALT ;;
{% endif %}
