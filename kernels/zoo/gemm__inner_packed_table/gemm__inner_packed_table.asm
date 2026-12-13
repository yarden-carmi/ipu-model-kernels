{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.store_ds ~ '.L' %}
{% set pack = 2 if out0_d3 <= 64 else 1 %}
{% set chunks = (out0_d3 * pack + 127) // 128 %}
{% set groups = (out0_d2 + pack - 1) // pack %}
{% macro negative(reg, count) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(count.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
    {% if (count // 2**bit) % 2 %}DEC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro mac(scalar, op='ACC.ADD', extra='') %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ iq }} ; {{ op }} {{ extra }} ;;
{% endmacro %}
{% macro taps(count, label) %}
    SET LR8 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    DEC LR8 1 ; INC LR1 127 ;;
    LD.MULT R0 LR6 {{ cr.w }} ; INC LR6 1 ;;
    LD.MULT R1 LR6 {{ cr.w }} ; INC LR6 1 ;;
    {% if count > 1 %}
    {% if count > 2 %}DEC LR7 {{ count - 2 }} ;;{% endif %}
{{ label }}_tap:
    {{ mac('LR8', extra='; INC LR8 1') }}
    {{ mac('LR1', extra='; INC LR1 1 ; ADD LR11 LR11 ' ~ cr.pitch ~ ' ; LD.MULT.CYCLIC LR11 ' ~ cr.in0 ~ ' LR0 ; INC LR7 1 ; BLT.S LR7 CR0 ' ~ label ~ '_tap') }}
    {% endif %}
    {{ mac('LR8', extra='; INC LR8 1') }}
    {{ mac('LR1', extra='; INC LR1 1') }}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ; DEC LR3 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR4 ; INC LR4 1 ;;
{% endfor %}
batch:
    SET LR6 CR0 ; SET LR5 CR0 ;;
    DEC LR6 1 ;;
channel:
    SET LR10 LR6 ; SET LR2 LR9 ;;
    {{ negative('LR12', groups - 1) }}
{% if chunks > 1 %}
spatial_group:
    {{ negative('LR15', chunks - 1) }}
{% endif %}
group:
    SET LR6 LR10 ; SET LR11 LR2 ; SET LR4 LR5 ;
    LD.MULT.CYCLIC LR4 {{ cr.b }} LR0 ;;
{% for i in range(3) %}
    {{ mac('CR1', 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD', '; INC LR4 1 ; LD.MULT.CYCLIC LR4 ' ~ cr.b ~ ' LR0' if not loop.last else '; LD.MULT.CYCLIC LR11 ' ~ cr.in0 ~ ' LR0') }}
{% endfor %}
{% macro dot(label) %}
{% if k > 128 %}
    SET LR13 CR0 ;;
    INC LR13 {{ (k - 1) // 128 }} ;;
{{ label }}_chunk:
    {{ taps(128, label ~ '_full') }}
    ADD LR11 LR11 {{ cr.pitch }} ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; DEC LR13 1 ;;
    BNE LR13 CR0 {{ label }}_chunk ;;
{% endif %}
    {{ taps((k - 1) % 128 + 1, label ~ '_tail') }}
{% endmacro %}
    {{ dot('hi') }}
    SET LR11 LR2 ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ;;
    {{ dot('lo') }}
{% macro activate(sd, suffix) %}
{% if act_out0 == 'hardsigmoid' %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ sd }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    {{ mac('CR1', 'ACC.SUB') }}
{% elif m == 1 %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
{% else %}
    BEQ {{ oq }} {{ cr.limits }}.L direct_{{ suffix }} ;;
    SET LR4 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ sd }} {{ oq }} {{ cr.tmp }} LR7 ;;
    SET LR13 CR0 ;;
    INC LR13 255 ;;
    INC LR13 255 ;;
samples_{{ suffix }}:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE generic {{ sd }} {{ oq }} {{ cr.tmp }} LR7 ; BLT.S LR7 LR13 samples_{{ suffix }} ;;
    SET LR7 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.average }} 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
average_{{ suffix }}:
    MULT.RC.VE LR0 {{ cr.average }} 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ; BLT.S LR7 LR13 average_{{ suffix }} ;;
    MULT.RC.VE LR0 {{ cr.average }} 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 {{ cr.average }} 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    B activated_{{ suffix }} ;;
direct_{{ suffix }}:
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ sd }} {{ oq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
activated_{{ suffix }}:
{% endif %}
{% endmacro %}
{% set fn = 'generic' if act_out0 == 'hardsigmoid' or m == 1 else 'identity' %}
{% if chunks > 1 or out0_d2 % pack %}
    BEQ {{ 'LR15' if chunks > 1 else 'LR12' }} CR0 tail_group ;;
    {{ activate(cr.store_ds ~ '.L', 'full') }}
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.store_ds }}.L {{ oq }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR2 1 {% if chunks > 1 %}; INC LR15 1{% else %}; INC LR12 1{% endif %} ; B group ;;
tail_group:
{% set sd = cr.store_ds ~ '.H' %}
{% else %}
{% set sd = cr.store_ds ~ '.L' %}
{% endif %}
    {{ activate(sd, 'last') }}
    ACTIVATE.QUANTIZE {{ fn }} {{ sd }} {{ oq }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR2 1 ; INC LR12 1 ; BLT.S LR12 CR0 {{ 'spatial_group' if chunks > 1 else 'group' }} ;;
    INC LR5 3 ; BLT.S LR5 {{ cr.limits }}.H channel ;;
    ADD LR9 LR9 {{ cr.batch_rows }} ; DEC LR14 1 ; BLT.S CR0 LR14 batch ;;
    HALT ;;
