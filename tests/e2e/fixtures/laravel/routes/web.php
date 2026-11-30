<?php

use App\Http\Controllers\ReportController;

Route::get('/reports', [ReportController::class, 'index']);
