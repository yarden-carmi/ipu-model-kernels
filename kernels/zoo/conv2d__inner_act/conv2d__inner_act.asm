{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_pair ~ '.L' %}
{% set tail = cr.ds_pair ~ '.H' %}
{% set source = cr.sampled %}
{% set panel = [in0_d1, 32 if s0_kw == 3 else 128]|min %}
{% set panels = in0_d1 // panel %}

{% macro taps(tag, again) %}
{% for x in range(s0_kw) %}
{% set delta = x - s0_padding %}
{% set index = ['LR2', 'LR0', 'LR1'][delta + 1] %}
{% set mask = ['LR1', 'LR0', 'LR2'][delta + 1] %}
    MULT.RC.VE {{ index }} LR9 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 ; INC LR10 1 ;;
    MULT.RC.VE {{ index }} LR10 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD {% if loop.last %}; INC LR7 1 {% if again %}; LD.MULT.CYCLIC LR7 {{ source }} LR0 ; BLT.S LR7 LR11 dots_{{ tag }}{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro offset(reg, n) %}
{% for i in range(0, n, 255) %}
    INC {{ reg }} {{ [255, n-i]|min }} ;;
{% endfor %}
{% endmacro %}

{% macro intersect(k, r, tag) %}
    SET {{ r }} LR3 ;;
{% if k < s0_padding %}    DEC {{ r }} {{ s0_padding - k }} ;;
    BLT.S {{ r }} CR0 {{ tag }} ;;
{% elif k > s0_padding %}    INC {{ r }} {{ k - s0_padding }} ;;
    BGE.S {{ r }} {{ cr.dims }}.L {{ tag }} ;;
{% endif %}
{% endmacro %}

{% macro vertical(k) %}
    {{ intersect(k, 'LR7', 'skip_' ~ k) }}
    SET LR7 CR0 ; SET LR8 CR0 ;;
    {{ offset('LR7', k * in0_d1) }}
    {{ offset('LR8', (k + 1) * in0_d1) }}
panels_{{ k }}:
{% if s0_stride == 2 %}    SET LR15 LR7 ;;{% endif %}
    ADD LR11 LR7 {{ cr.panel_step }} ; LD.MULT R0 LR5 {{ cr.weights }} ; SET LR9 LR2 ; SET LR10 LR12 ;;
    DEC LR11 2 ; INC LR5 1 ; LD.MULT R1 LR5 {{ cr.weights }} ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR7 {{ source }} LR0 ;;
dots_{{ k }}:
    {{ taps(k, true) }}
    {{ taps(k, false) }}
{% if s0_stride == 2 %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 LR15 ; SET LR9 LR2 ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR7 {{ source }} LR0 ;;
third_{{ k }}:
    MULT.RC.VE LR0 LR9 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ source }} LR0 ; BLT.S LR7 LR11 third_{{ k }} ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 ; INC LR7 1 ;;
{% endif %}
    BLT.S LR7 LR8 panels_{{ k }} ;;
{% if k != s0_padding %}
    B end_{{ k }} ;;
skip_{{ k }}:
    INC LR5 {{ (1 + s0_stride) * panels }} ;;
{% endif %}
end_{{ k }}:
{% endmacro %}

{# Stage only the input rows shared by the current output stripe. #}
{% macro sample(k) %}
    {{ intersect(k, 'LR7', 'sample_end_' ~ k) }}
    SET LR13 CR0 ;;
    {{ offset('LR13', k * in0_d1) }}
sample_{{ k }}:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
{% if s0_stride == 2 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR0 ; SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on_inv off LR8 ; INC LR8 2 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.sampled }} LR13 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ qi }} {{ cr.sampled }} LR13 ;;
{% endif %}
    INC LR13 1 ; ADD LR7 LR7 {{ cr.dims }}.L ;;
    BLT.S LR7 {{ cr.input_rows }} sample_{{ k }} ;;
sample_end_{{ k }}:
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR1 CR1 ; DEC LR2 1 ; INC LR12 127 ;;
    SET LR3 CR0 ; SET LR14 CR0 ;;
row:
{% for k in range(s0_kh) %}{{ sample(k) }}{% endfor %}
    SET LR5 CR0 ; SET LR6 LR14 ;;
channel:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
{% for k in range(s0_kh) %}{{ vertical(k) }}{% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 {{ out0_d2 }} ; BLT.S LR5 {{ cr.weight_rows }} channel ;;
    INC LR3 {{ s0_stride }} ; INC LR14 1 ; BLT.S LR14 {{ cr.dims }}.H row ;;
    HALT ;;
