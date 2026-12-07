{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.ds_pair ~ '.L' %}
{% set tail = cr.ds_pair ~ '.H' %}
{% set ic = (in0_d3 + 127) // 128 %}
{% set oc = (out0_d3 + 127) // 128 %}
{% set work = (stride*out0_d3 + 127) // 128 %}
{% set packed = out0_d3 <= 64 %}
{% set dest = cr.tmp if packed else cr.out0 %}
{% set dstrow = 'LR7' if packed else 'LR6' %}
{# Read complete chunks in place. A positive horizontal tap on a partial
   chunk can reach physical padding, which is not a valid input pixel;
   clear that tail with the input-width DS before shifting the window. #}
{% set stage = stride == 2 or (in0_d3 % 128 != 0 and kw - 1 > padding) %}
{% set decimate = stride == 2 and work == 1 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}

{% macro input_y(reg) %}
{% if not packed %}    SET {{ reg }} LR7 ;
{% elif ic == 1 %}    SET {{ reg }} LR5 ;
{% else %}    ADD {{ reg }} LR5 LR5 ;
{% endif %}
{% endmacro %}

{# Keep only two completed scanlines in scratch. The byte lists select
   consecutive lanes and place both scanlines in the channel's output row. #}
{% macro pack_pair() %}
    SET LR3 {{ cr.stage_size }}.L ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR3 2 ; LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ; INC LR8 3 ;;
{% for byte in [2, 1, 0] %}
{% for bit in range(8) %}    ADD LR8 LR8 LR8 ;;
{% endfor %}
{% if byte %}    INC LR8 {{ byte }} ;;{% endif %}
{% endfor %}
    SET LR9 LR8 ; SET LR13 LR8 ;;
    ADDBI LRD8 4 ;;
    SET LR9 LR8 ; SET LR8 LR13 ;;
    SET LR10 LR8 ; SET LR11 LR9 ; SET LR14 LR9 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
{% for slot in range(2) %}
{% if slot %}
    INC LR3 1 ;; BLT.S LR7 LR3 pack_single ;;
    LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ;;
    SET LR8 LR13 ; SET LR9 LR14 ; SET LR10 LR13 ;;
    SET LR11 LR14 ;;
    ADDBI LRD10 {{ out0_d3 }} ;;
{% endif %}
{% set ns = namespace(prev=0) %}
{% for chunk in range((out0_d3 + 7)//8) %}
{% set start = [0, [chunk*8, out0_d3-8]|min]|max %}
{% set delta = start - ns.prev %}
{% if delta %}    ADDBI LRD8 {{ delta }} ; ADDBI LRD10 {{ delta }} ;;{% endif %}
{% if out0_d3 < 8 %}    ADDBI LRD8 {{ out0_d3-8 }} ; ADDBI LRD10 {{ out0_d3-8 }} ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD8 LRD10 {{ [0,8-out0_d3]|max }} ;;
{% set ns.prev = start %}
{% endfor %}
{% endfor %}
    {{ store_packed(cr.stage_size ~ '.H') }}
    B pair_stored ;;
pack_single:
    {{ store_packed(tail) }}
pair_stored:
{% endmacro %}

{% macro store_packed(ds) %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }} {{ qo }} {{ cr.out0 }} LR6 ; INC LR6 1 ;;
{% endmacro %}

{# Gather one window row across channels; clean the physical width tail
   before a horizontal shift can bring its padding into the image. #}
{% macro gather() %}
    SET LR8 LR5 ; {{ input_y('LR14') }} SET LR4 CR0 ;;
    SET LR15 LR5 ;;
{% if decimate %}    SET LR2 {{ cr.stage_size }}.L ;;
    INC LR2 1 ;;
{% endif %}
    INC LR15 {{ kh }} ;;
gather_y:
    BLT.S LR8 CR0 gather_skip ;;
    BGE.S LR8 {{ cr.input_dims }}.H gather_skip ;;
    SET LR9 LR14 ; SET LR13 CR0 ;;
gather_channel:
{% for i in range(ic) %}
{% if i %}INC LR9 1 ;;{% endif %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.limits ~ '.H' if i == ic-1 else full }} {{ qi }} {{ cr.tmp }} LR4 ; INC LR4 1 ;;
{% endfor %}
{% if decimate %}
    SET LR3 LR2 ;;
{% for k in range(kw) %}
    SET LR10 LR1 ; SET LR11 CR0 ;;
    {{ offset('LR10', k-padding) }}
    {{ offset('LR11', padding-k) }}
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR1 ;;
    MULT.RC.VE LR10 CR1 0 LR11 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR0 ;;
    SET LR15 CR0 ;;
    MULT.RC.VE LR10 CR1 0 LR11 {{ full }} {{ qi }} ; ACC.STRIDE 64 on_inv off LR15 ; INC LR15 2 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.tmp }} LR3 ;;
{% if not loop.last %}    ADD LR3 LR3 {{ cr.stage_step }} ;;
{% endif %}
{% endfor %}
    INC LR2 1 ;;
{% endif %}
    INC LR13 1 ; ADD LR9 LR9 {{ cr.input_dims }}.L ;;
{% if ic > 1 %}DEC LR9 {{ ic-1 }} ;;{% endif %}
    BLT.S LR13 {{ cr.panel_dims }}.L gather_channel ;;
    B gather_next ;;
gather_skip:
    ADD LR4 LR4 {{ cr.stage_step }} ;;
{% if decimate %}    ADD LR2 LR2 {{ cr.stage_step }} ;;
{% endif %}
gather_next:
{% if decimate %}{% for i in range(kw-1) %}    ADD LR2 LR2 {{ cr.stage_step }} ;;
{% endfor %}{% endif %}
    INC LR8 1 ; INC LR14 {{ ic }} ;;
{% if decimate %}    SET LR15 LR5 ;;
    INC LR15 {{ kh }} ;;
{% endif %}
    BLT.S LR8 LR15 gather_y ;;
{% if decimate %}    SET LR2 LR1 ;;
    INC LR2 128 ;;
{% endif %}
{% endmacro %}

{# The outer product now broadcasts a coefficient across a spatial row.
   Keep both digits resident, and reuse each loaded row across horizontal taps. #}
{% macro block(b) %}
    SET LR4 LR12 ; SET LR8 LR5 ; {% if stage %}SET LR14 CR1 ;{% else %}{{ input_y('LR14') }}{% endif %} ;;
    LD.MULT.CYCLIC LR4 {{ cr.weights }} LR1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR1 ; INC LR4 1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; SET LR15 LR5 ; INC LR4 1 ;;
    INC LR15 {{ kh }} {% if b %}; INC LR14 {{ b }}{% endif %} ;;
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR2 ;;
ky_{{b}}:
    BLT.S LR8 CR0 skip_y_{{b}} ;;
    BGE.S LR8 {{ cr.input_dims }}.H skip_y_{{b}} ;;
    SET LR9 LR14 ; SET LR13 CR0 ;;
{% if decimate %}    ADD LR9 LR9 {{ cr.stage_size }}.L ;;
{% endif %}
panel_{{b}}:
    LD.MULT R0 LR4 {{ cr.weights }} ; SET LR10 CR0 ;;
    LD.MULT R1 LR4 {{ cr.weights }} ; INC LR4 1 ; SET LR11 LR1 ;;
    INC LR4 1 ; DEC LR10 1 ; DEC LR11 1 ;;
{% if stride == 2 %}    INC LR4 1 ;;{% endif %}
channel_{{b}}:
{% if decimate %}
    SET LR3 LR9 ; SET LR2 LR11 ;;
{% elif b < ic %}
    LD.MULT.CYCLIC LR9 {{ cr.tmp if stage else cr.in0 }} LR1 ;;
{% else %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR1 ;;
{% endif %}
{% if b > 0 and b-1 < ic %}
    SET LR3 LR9 ;; DEC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.tmp if stage else cr.in0 }} LR0 ;;
{% endif %}
{% if b+1 < ic %}
    SET LR3 LR9 ;; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.tmp if stage else cr.in0 }} LR2 ;;
{% endif %}
{% if not decimate %}    SET LR3 LR1 ;;
{% endif %}
{% for k in range(kw) %}
{% set dx = k-padding %}
{% if decimate %}
    LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR1 ;;
    MULT.RC.VE LR1 LR10 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1 ;;
    MULT.RC.VE LR1 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1 {% if not loop.last %}; ADD LR3 LR3 {{ cr.stage_step }}{% endif %} ;;
{% else %}
    MULT.RC.VE LR3 LR10 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1 {% if k %}; INC LR3 1{% elif padding %}; DEC LR3 {{ padding }}{% endif %} ;;
    MULT.RC.VE LR3 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1
{% if loop.last %}    ; {% if stage %}INC LR9 {{ ic }}{% else %}ADD LR9 LR9 {{ cr.input_dims }}.L{% endif %} ; INC LR13 1{% endif %} ;;
{% endif %}
{% endfor %}
{% if decimate %}
    SET LR3 LR4 ;;
    DEC LR3 1 ; LD.MULT R1 LR3 {{ cr.weights }} ;;
    SET LR3 LR9 ;;
{% for k in range(kw) %}
    LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR1 ;;
    MULT.RC.VE LR1 LR2 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR2 1 {% if loop.last %}; INC LR9 1 ; INC LR13 1{% else %}; ADD LR3 LR3 {{ cr.stage_step }}{% endif %} ;;
{% endfor %}
    SET LR3 LR4 ;;
    DEC LR3 2 ; LD.MULT R1 LR3 {{ cr.weights }} ;;
{% endif %}
    BGE.S LR13 {{ cr.panel_dims }}.L next_y_{{b}} ;;
    BLT.S LR10 {{ cr.panel_dims }}.H channel_{{b}} ;;
    B panel_{{b}} ;;
skip_y_{{b}}:
    ADD LR4 LR4 {{ cr.weight_dims }}.L ;;
next_y_{{b}}:
    INC LR8 1 ; {% if decimate %}ADD LR14 LR14 {{ cr.stage_step }}{% elif stage %}ADD LR14 LR14 {{ cr.stage_step }}{% else %}INC LR14 {{ ic }}{% endif %} ;;
{% if decimate %}{% for i in range(kw-1) %}    ADD LR14 LR14 {{ cr.stage_step }} ;;
{% endfor %}{% endif %}
    BLT.S LR8 LR15 ky_{{b}} ;;
{% if stride == 1 or decimate %}
{% if decimate %}    SET LR2 LR1 ;; INC LR2 128 ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail if b == oc-1 else full }} {{ qo }} {{ dest }} {{ dstrow }} ; INC {{ dstrow }} 1 ;;
{% else %}
    SET LR3 {{ cr.stage_size }}.L ;;
    {% if b %}INC LR3 1 ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ qo }} {{ cr.tmp }} LR3 ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR6 CR0 ;;
    INC LR2 128 ; SET LR12 CR1 ; DEC LR6 1 ;;
out_channel:
    SET LR5 CR0 ; SET LR7 CR0 ;;
    {{ offset('LR5', -padding) }}
{% if not packed %}    {{ offset('LR7', -padding*ic) }}{% endif %}
{% if packed %}
out_pair:
    SET LR7 {{ cr.stage_size }}.L ;; DEC LR7 3 ;;
{% endif %}
out_y:
{% if stage %}{{ gather() }}{% endif %}
{% for b in range(work if stride == 2 else oc) %}
    {{ block(b) }}
{% endfor %}
{% if stride == 2 and not decimate %}
    SET LR3 {{ cr.stage_size }}.L ;;
    LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.STRIDE 64 on off LR0 ;;
{% if work > 1 %}
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR1 ;;
    SET LR3 CR0 ;; MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.STRIDE 64 on off LR3 ; INC LR3 2 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ qo }} {{ dest }} {{ dstrow }} ; INC {{ dstrow }} 1 ;;
{% endif %}
{% if packed %}
    INC LR5 {{ stride }} ; SET LR3 {{ cr.stage_size }}.L ;;
    DEC LR3 1 ; BGE.S LR5 {{ cr.limits }}.L finish_pair ;;
    BLT.S LR7 LR3 out_y ;;
finish_pair:
    {{ pack_pair() }}
    BLT.S LR5 {{ cr.limits }}.L out_pair ;;
{% else %}
    INC LR5 {{ stride }} ; INC LR7 {{ stride*ic }} ;;
    BLT.S LR5 {{ cr.limits }}.L out_y ;;
{% endif %}
    ADD LR12 LR12 {{ cr.weight_dims }}.H ;;
    BLT.S LR12 {{ cr.weights_end }} out_channel ;;
    HALT ;;
